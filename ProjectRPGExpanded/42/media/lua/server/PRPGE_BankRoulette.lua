-- Survivor PDA 1.0.12 (user): ROULETTE rooms of the LUCKY SURVIVOR casino, decided on the server (single player: the same
-- code on the player's game). A survivor creates a ROOM (a name, an optional password, a number of seats up to
-- BankRouletteMaxPlayers); others see the list and join (with the password). Every room plays non-stop rounds:
--   bet     BankRouletteBetSeconds (30) real seconds: every chip is paid from the bank account at once and shown on the
--           table of everyone in the room (the room goes out to its members when it changed, at most 4 times a second);
--           chips can be put on and taken off until the time is up (user: no READY, the wheel never goes early)
--   spin    the number is drawn here (1 of 37) when the bets close; D.SPIN_MS for the wheel on every PDA
--   result  every bet paid to its owner's account (stake x 36 / numbers covered), D.RESULT_MS, then a new round
-- A survivor with no bet sits the round out. Each survivor who played a round adds $1 to the casino jackpot
-- (PRPGE_BankCasino X.Feed). Rooms live while the world runs (not saved). User: a room with nobody in it closes for
-- everyone at once (a wheel already turning pays its bets first). A survivor who leaves (or left the server 20 s ago)
-- while the room takes bets gets the chips back; bets on a turning wheel are still paid. Module PRPGERoulette.
if isClient and isClient() then return {} end
local S=require 'PRPGE_BankServer'
local X=require 'PRPGE_BankCasino'
local D=require 'PRPGE_RouletteData'
local R={MODULE='PRPGERoulette',rooms={},seq=0,MAX_ROOMS=24,GONE_MS=20000,SEND_MS=250,RATE=15}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function ms() local ok,v=pcall(getTimestampMs);return ok and tonumber(v) or 0 end
local function cfg(key,default) local ok,v=pcall(function() return require('PRPGE_Settings').Get(key) end);if ok and v~=nil then return v end;return default end
local function num(key,default,lo,hi) local v=tonumber(cfg(key,default));if not v or v~=v then v=default end;return math.max(lo,math.min(hi,v)) end
function R.Min() return math.floor(num('BankRouletteMin',10,1,1000000)) end
function R.Max() if S.PartOn and not S.PartOn('roulette') then return 0 end;return math.floor(num('BankRouletteMax',5000,0,10000000)) end   -- 1.0.12: switched off = closed        -- a survivor's whole stake in one round (0 = closed)
function R.MaxPlayers() return math.floor(num('BankRouletteMaxPlayers',8,1,10)) end
function R.BetMs() return math.floor(num('BankRouletteBetSeconds',30,10,300))*1000 end
local function user(p) local ok,u=pcall(function() return p:getUsername() end);return ok and u and tostring(u) or '' end
-- a whole amount from a client (NaN, infinity, text = 0)
local function whole(v) v=tonumber(v);if not v or v~=v or v==math.huge or v==-math.huge then return 0 end;return math.floor(v) end
R.Whole=whole
local function empty(t) for _ in pairs(t) do return false end;return true end
-- the chips a survivor has on a table, kept in the account (a.rlOpen) until the round pays: rooms are not saved, so a
-- stake left there after a restart / quitting goes back to the account when the world starts again
local function stake(a,d) if a then local v=(tonumber(a.rlOpen) or 0)+d;if v>0 then a.rlOpen=v else a.rlOpen=nil end end end
local function clean(s,n) s=tostring(s or ''):gsub('[%c]',' ');if #s>n then s=s:sub(1,n) end;return s end
local function send(p,cmd,args)
 if single() then if triggerEvent then triggerEvent('OnServerCommand',R.MODULE,cmd,args) end
 elseif p and sendServerCommand then sendServerCommand(p,R.MODULE,cmd,args) end
end
local function online()
 local out={}
 for _,p in ipairs(S.Online()) do local u=user(p);if u~='' then out[u]=p end end
 return out
end
local function account(u) local d=S.Data();local a=d.users[u];if type(a)=='table' then return a end end   -- the account a bet was paid from
----------------------------------------------------------------------------
-- rooms
----------------------------------------------------------------------------
function R.RoomOf(u) for _,rm in pairs(R.rooms) do if rm.seats[u] then return rm end end end
local function seatCount(rm) local n=0;for _ in pairs(rm.seats) do n=n+1 end;return n end
local function freeColour(rm)
 local used={};for _,s in pairs(rm.seats) do used[s.c]=true end
 for i=1,#D.SEAT do if not used[i] then return i end end
 return 1
end
local function newRound(rm,t)
 rm.round=(rm.round or 0)+1;rm.phase='bet';rm.endsAt=t+R.BetMs();rm.num=nil;rm.bets={};rm.order={};rm.paid={}
 rm.dirty=true
end
function R.Create(p,args)
 local u=user(p);if u=='' then return 'BankFailed' end
 if R.Max()<=0 then return 'RLOff' end
 if R.RoomOf(u) then return 'RLInRoom' end
 local n=0;for _ in pairs(R.rooms) do n=n+1 end;if n>=R.MAX_ROOMS then return 'RLFull' end
 local name=clean(args.name,24);if name:gsub('%s','')=='' then name=S.Name(p) end
 local want=whole(args.max);if want<1 then want=R.MaxPlayers() end
 local maxp=math.max(1,math.min(R.MaxPlayers(),want))
 R.seq=R.seq+1;local id='r'..R.seq
 local rm={id=id,name=name,pw=clean(args.pw,16),max=maxp,owner=u,seats={},hist={}}
 R.rooms[id]=rm;newRound(rm,ms())
 return R.Sit(p,rm)
end
function R.Sit(p,rm)
 local u=user(p)
 rm.seats[u]={n=S.Name(p),c=freeColour(rm),at=ms()}
 rm.dirty=true
 return nil,{room=rm.id}
end
function R.Join(p,args)
 local u=user(p);if u=='' then return 'BankFailed' end
 local rm=R.rooms[tostring(args.id or '')];if not rm then return 'RLNoRoom' end
 local here=R.RoomOf(u);if here==rm then return nil,{room=rm.id} end
 if rm.pw~='' and tostring(args.pw or '')~=rm.pw then return 'RLPassword' end
 if seatCount(rm)>=rm.max then return 'RLRoomFull' end
 if here then R.Leave(p) end
 return R.Sit(p,rm)
end
-- a survivor out of the room: the chips back while it takes bets (a turning wheel still pays them); nobody left = closed
function R.Unseat(rm,u)
 local back=0
 if rm.phase=='bet' then back=R.Refund(rm,u) end
 rm.seats[u]=nil;rm.dirty=true
 if rm.owner==u then for v in pairs(rm.seats) do rm.owner=v;break end end
 if seatCount(rm)==0 and rm.phase~='spin' then R.rooms[rm.id]=nil end   -- user: nobody inside = the room ends for everyone
 return back
end
function R.Leave(p)
 local u=user(p);local rm=R.RoomOf(u);if not rm then return nil,{} end
 local back=R.Unseat(rm,u);local a=account(u)
 return nil,{left=rm.id,back=back,bal=a and a.bal}
end
----------------------------------------------------------------------------
-- bets (only while the round takes bets; every chip from the account at once)
----------------------------------------------------------------------------
local function mine(rm,u) rm.bets[u]=rm.bets[u] or {};return rm.bets[u] end
local function staked(rm,u) local t=0;for _,v in pairs(rm.bets[u] or {}) do t=t+v end;return t end
function R.Bet(p,args)
 local u=user(p);local rm=R.RoomOf(u);if not rm then return 'RLNoRoom' end
 if rm.phase~='bet' then return 'RLClosed' end
 local key=tostring(args.key or '');if not D.Numbers(key) then return 'RLBadBet' end
 local amt=whole(args.amt);if amt<R.Min() then return 'BankBadAmount' end
 if staked(rm,u)+amt>R.Max() then return 'RLTableMax' end
 local a=S.Account(p);if not (a and a.opened) then return 'BankNoAccount' end
 if (tonumber(a.bal) or 0)<amt then return 'BankNoFunds' end
 a.bal=a.bal-amt;stake(a,amt);local b=mine(rm,u);b[key]=(b[key] or 0)+amt
 rm.order[u]=rm.order[u] or {};table.insert(rm.order[u],{key,amt})
 rm.dirty=true
 return nil,{bal=a.bal,key=key,amt=amt}
end
-- chips back to the account: the last chip (UNDO), all of them (CLEAR) or the chips on one bet (TAKE: the amount, at
-- most what is there); the list of chips in the order they were put down follows
local function takeOff(rm,u,key,amt)
 local b=rm.bets[u];local have=b and b[key] or 0;amt=math.min(have,amt or have);if amt<=0 then return 0 end
 b[key]=have-amt;if b[key]<=0 then b[key]=nil end
 local st=rm.order[u] or {};local left=amt
 for i=#st,1,-1 do if left<=0 then break end;local e=st[i];if e[1]==key then local x=math.min(e[2],left);e[2]=e[2]-x;left=left-x;if e[2]<=0 then table.remove(st,i) end end end
 rm.dirty=true
 return amt
end
function R.Refund(rm,u)
 local back=0;for _,v in pairs(rm.bets[u] or {}) do back=back+(tonumber(v) or 0) end
 rm.bets[u]=nil;rm.order[u]=nil;rm.dirty=true
 local a=account(u);if a and back>0 then a.bal=(tonumber(a.bal) or 0)+back;stake(a,-back) end
 return back
end
function R.Undo(p,all,key,amt)
 local u=user(p);local rm=R.RoomOf(u);if not rm then return 'RLNoRoom' end
 if rm.phase~='bet' then return 'RLClosed' end
 local a=S.Account(p);if not (a and a.opened) then return 'BankNoAccount' end
 local back=0
 if key then local n=whole(amt);back=takeOff(rm,u,tostring(key),n>0 and n or nil)
 elseif all then back=R.Refund(rm,u);return nil,{bal=a.bal,back=back}   -- (Refund pays it back)
 else local st=rm.order[u] or {};local last=st[#st];if last then key=last[1];back=takeOff(rm,u,last[1],last[2]) end end
 a.bal=a.bal+back;stake(a,-back)
 return nil,{bal=a.bal,back=back,key=key}
end
----------------------------------------------------------------------------
-- the rounds
----------------------------------------------------------------------------
-- every bet of the round paid to its owner's account; each one who played adds $1 to the jackpot
function R.Settle(rm)
 local n=rm.num;rm.paid={}
 local on=online()
 for u,b in pairs(rm.bets) do
  local st,won=0,0
  for k,v in pairs(b) do st=st+v;won=won+D.Pays(k,v,n) end
  if st>0 then
   local a=account(u)
   if a then a.bal=(tonumber(a.bal) or 0)+won;a.rlOpen=nil;if X.Log then X.Log(a,'roulette',won-st) end end
   X.Feed(st)   -- one play, +1 (user)
   rm.paid[u]={st=st,won=won}
   local p=on[u];if p then send(p,'Paid',{room=rm.id,round=rm.round,num=n,st=st,won=won,bal=a and a.bal}) end
  end
 end
end
function R.Step(rm,t)
 if rm.phase=='bet' and t>=rm.endsAt then   -- user: always the whole time to bet
  rm.phase='spin';rm.num=S.Rand(37);rm.endsAt=t+D.SPIN_MS;rm.dirty=true
 elseif rm.phase=='spin' and t>=rm.endsAt then
  R.Settle(rm);rm.phase='result';rm.endsAt=t+D.RESULT_MS;rm.dirty=true
  table.insert(rm.hist,1,rm.num);while #rm.hist>14 do table.remove(rm.hist) end
 elseif rm.phase=='result' and t>=rm.endsAt then newRound(rm,t) end
end
-- what every PDA in the room is sent: seats (name, colour, stake), every chip on the table, the phase and time
function R.View(rm,t)
 local seats={}
 for u,s in pairs(rm.seats) do seats[#seats+1]={u=u,n=s.n,c=s.c,st=staked(rm,u),w=rm.paid and rm.paid[u] and rm.paid[u].won or nil} end
 table.sort(seats,function(a,b) return a.c<b.c end)
 local bets={};for u,b in pairs(rm.bets) do local c=rm.seats[u] and rm.seats[u].c or 0;for k,v in pairs(b) do bets[#bets+1]={u=u,c=c,k=k,a=v} end end
 return {id=rm.id,name=rm.name,max=rm.max,owner=rm.owner,lock=rm.pw~='',round=rm.round,phase=rm.phase,endsAt=rm.endsAt,now=t,
  num=(rm.phase~='bet') and rm.num or nil,seats=seats,bets=bets,hist=rm.hist,min=R.Min(),tmax=R.Max(),spin=D.SPIN_MS}
end
function R.List()
 local out={}
 for id,rm in pairs(R.rooms) do out[#out+1]={id=id,name=rm.name,n=seatCount(rm),max=rm.max,lock=rm.pw~='',phase=rm.phase,owner=rm.seats[rm.owner] and rm.seats[rm.owner].n or rm.owner} end
 table.sort(out,function(a,b) return a.id<b.id end)
 return out
end
local lastSend=0
function R.Tick()
 if isClient and isClient() then return end
 if empty(R.rooms) then return end
 local t=ms();local on=nil
 local ids={};for id in pairs(R.rooms) do ids[#ids+1]=id end
 for _,id in ipairs(ids) do local rm=R.rooms[id]
  -- a survivor who left the server leaves the room after a while
  if not single() then
   on=on or online()
   local us={};for u in pairs(rm.seats) do us[#us+1]=u end
   for _,u in ipairs(us) do local s=rm.seats[u]
    if s then if on[u] then s.gone=nil elseif not s.gone then s.gone=t elseif t-s.gone>R.GONE_MS then R.Unseat(rm,u) end end
   end
  end
  if rm and R.rooms[id] then
   R.Step(rm,t)   -- an empty room is only kept while its wheel turns: its bets are paid, then it closes
   if seatCount(rm)==0 and rm.phase~='spin' then R.rooms[id]=nil end
  end
 end
 if t-lastSend<R.SEND_MS then return end
 lastSend=t;on=on or online()
 for _,rm in pairs(R.rooms) do
  if rm.dirty then
   rm.dirty=false;local v=R.View(rm,t)
   for u in pairs(rm.seats) do local p=on[u];if p then send(p,'Room',v) end end
  end
 end
end
----------------------------------------------------------------------------
-- commands (own module and rate: a chip a click)
----------------------------------------------------------------------------
local rate={}
function R.Handle(p,cmd,args)
 if not p then return end
 args=type(args)=='table' and args or {}
 local u=user(p);local t=ms();local l=rate[u]
 if l and t-l.at<1000 then l.n=l.n+1;if l.n>R.RATE then return end else rate[u]={at=t,n=1} end
 local e,info
 if not S.Enabled() then e='FeatureDisabled'
 elseif cmd=='List' then send(p,'Rooms',{rooms=R.List(),min=R.Min(),tmax=R.Max(),maxp=R.MaxPlayers(),bet=R.BetMs()/1000,room=(R.RoomOf(u) or {}).id});return
 elseif cmd=='Create' then e,info=R.Create(p,args)
 elseif cmd=='Join' then e,info=R.Join(p,args)
 elseif cmd=='Leave' then e,info=R.Leave(p)
 elseif cmd=='Bet' then e,info=R.Bet(p,args)
 elseif cmd=='Undo' then e,info=R.Undo(p,false)
 elseif cmd=='Clear' then e,info=R.Undo(p,true)
 elseif cmd=='Take' then e,info=R.Undo(p,false,args.key,args.amt)
 else return end
 send(p,'Result',{op=cmd,ok=e==nil,code=e,info=info})
 local rm=R.RoomOf(u)
 if rm and (cmd=='Create' or cmd=='Join') then send(p,'Room',R.View(rm,t)) end
end
if Events and Events.OnClientCommand then
 Events.OnClientCommand.Add(function(module,command,p,args) if module==R.MODULE then R.Handle(p,command,args) end end)
end
-- stakes of rooms that ended with the world (a restart, quitting single player) go back to their accounts
function R.Orphans()
 if isClient and isClient() then return 0 end
 local d=S.Data();local n=0
 for u,a in pairs(d.users or {}) do
  local v=type(a)=='table' and tonumber(a.rlOpen) or nil
  if v and v>0 and not R.RoomOf(u) then a.bal=(tonumber(a.bal) or 0)+math.floor(v);a.rlOpen=nil;n=n+1 end
 end
 if n>0 then print('[PRPGE Roulette] chips of '..n..' survivor(s) left on tables back to their accounts') end
 return n
end
if Events then
 if Events.OnGameStart then Events.OnGameStart.Add(function() pcall(R.Orphans) end) end
 if Events.OnServerStarted then Events.OnServerStarted.Add(function() pcall(R.Orphans) end) end
end
PRPGE_SP_Roulette=function(p,cmd,args) if not single() then return false end;R.Handle(p,cmd,args);return true end
do local okT,Tick=pcall(require,'PRPGE_Tick');if okT and type(Tick)=='table' and Tick.Add then Tick.Add(R.Tick,15,'Roulette') end end
-- the bank page knows the table limits (the casino lobby opens the game)
local snap=S.Snapshot
S.Snapshot=function(p,...)
 local out=snap(p,...)
 if type(out)=='table' and type(out.casino)=='table' then out.casino.roulette={min=R.Min(),max=R.Max(),maxp=R.MaxPlayers(),bet=R.BetMs()/1000} end
 return out
end
PRPGE_BankRoulette=R
return R
