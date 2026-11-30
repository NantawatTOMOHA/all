-- Survivor PDA 1.0.12 (user): LUCKY DICE of the LUCKY SURVIVOR casino - LIAR'S DICE between survivors, decided on the
-- server (single player: the same code on the player's game). Module PRPGEDice. Rules in shared/PRPGE_DiceData.lua.
--   rooms   like the roulette and the poker: a name, an optional password, 2..BankDiceMaxPlayers seats and the STAKE of a
--           game (BankDiceMinStake .. BankDiceMaxStake, chosen by the creator); a room with nobody in it closes at once
--   a game  starts when two or more seated survivors can pay the stake: it leaves each bank account into the POT, every
--           survivor rolls D.DICE dice under a cup (only their own are sent to them); a random survivor bids first,
--           then each in seat order bids higher or calls LIAR! on the bid before - every cup is lifted, the loser of
--           the call loses a die and starts the next roll; no dice = out; the last survivor with dice takes the whole
--           pot into their account (no house cut). BankDiceTurnSeconds to act, then the smallest higher bid (or LIAR!
--           when none is left). A survivor who leaves (or is away GONE_MS) is out and leaves their stake in the pot.
--   money   a.dcOpen = the stake in a game still running, back to the account after a restart; the result of every
--           game in the bank history ('dice'); +1 jackpot a survivor who played a game.
if isClient and isClient() then return {} end
local S=require 'PRPGE_BankServer'
local X=require 'PRPGE_BankCasino'
local D=require 'PRPGE_DiceData'
local R={MODULE='PRPGEDice',rooms={},seq=0,MAX_ROOMS=24,GONE_MS=20000,SEND_MS=250,RATE=12}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function ms() local ok,v=pcall(getTimestampMs);return ok and tonumber(v) or 0 end
local function cfg(key,default) local ok,v=pcall(function() return require('PRPGE_Settings').Get(key) end);if ok and v~=nil then return v end;return default end
local function num(key,default,lo,hi) local v=tonumber(cfg(key,default));if not v or v~=v then v=default end;return math.max(lo,math.min(hi,v)) end
function R.On() if S.PartOn and not S.PartOn('dice') then return false end;return true end
function R.MinStake() return math.floor(num('BankDiceMinStake',50,1,100000000)) end
function R.MaxStake() return math.max(R.MinStake(),math.floor(num('BankDiceMaxStake',5000,1,100000000))) end
function R.MaxPlayers() return math.floor(num('BankDiceMaxPlayers',6,2,D.SEATS_MAX)) end
function R.TurnMs() return math.floor(num('BankDiceTurnSeconds',20,10,120))*1000 end
local function user(p) local ok,u=pcall(function() return p:getUsername() end);return ok and u and tostring(u) or '' end
local function whole(v) v=tonumber(v);if not v or v~=v or v==math.huge or v==-math.huge then return 0 end;return math.floor(v) end
R.Whole=whole
local function clean(s,n) s=tostring(s or ''):gsub('[%c]',' ');if #s>n then s=s:sub(1,n) end;return s end
local function send(p,cmd,args)
 if single() then if triggerEvent then triggerEvent('OnServerCommand',R.MODULE,cmd,args) end
 elseif p and sendServerCommand then sendServerCommand(p,R.MODULE,cmd,args) end
end
local function online() local out={};for _,p in ipairs(S.Online()) do local u=user(p);if u~='' then out[u]=p end end;return out end
local function account(u) local d=S.Data();local a=d.users[u];if type(a)=='table' then return a end end
local function look(p) local ok,M=pcall(require,'PRPGE_MailServer');if ok and type(M)=='table' and M.Look then local ok2,l=pcall(M.Look,p);if ok2 then return l end end end
local function count(t) local n=0;for _ in pairs(t) do n=n+1 end;return n end
local function roll() return S.Rand(6)+1 end
----------------------------------------------------------------------------
-- rooms and seats
----------------------------------------------------------------------------
function R.RoomOf(u) for _,rm in pairs(R.rooms) do if rm.seats[u] then return rm end end end
local function freePos(rm) local used={};for _,s in pairs(rm.seats) do used[s.pos]=true end;for i=1,rm.max do if not used[i] then return i end end end
function R.Create(p,args)
 local u=user(p);if u=='' then return 'BankFailed' end
 if not R.On() then return 'DCOff' end
 if R.RoomOf(u) then return 'RLInRoom' end
 if count(R.rooms)>=R.MAX_ROOMS then return 'RLFull' end
 local a=S.Account(p);if not (a and a.opened) then return 'BankNoAccount' end
 local stake=whole(args.stake);if stake<=0 then stake=R.MinStake() end
 stake=math.max(R.MinStake(),math.min(R.MaxStake(),stake))
 if (tonumber(a.bal) or 0)<stake then return 'DCNoStake' end
 local name=clean(args.name,24);if name:gsub('%s','')=='' then name=S.Name(p) end
 local want=whole(args.max);if want<2 then want=R.MaxPlayers() end
 R.seq=R.seq+1;local id='d'..R.seq
 local rm={id=id,name=name,pw=clean(args.pw,16),max=math.max(2,math.min(R.MaxPlayers(),want)),stake=stake,owner=u,seats={},phase='wait',gameNo=0}
 R.rooms[id]=rm
 return R.Sit(p,rm)
end
function R.Sit(p,rm)
 local u=user(p);local pos=freePos(rm);if not pos then return 'RLRoomFull' end
 rm.seats[u]={n=S.Name(p),pos=pos,look=look(p),at=ms()}
 rm.dirty=true
 if rm.phase=='wait' then R.MaybeStart(rm,ms()) end
 return nil,{room=rm.id}
end
function R.Join(p,args)
 local u=user(p);if u=='' then return 'BankFailed' end
 if not R.On() then return 'DCOff' end
 local rm=R.rooms[tostring(args.id or '')];if not rm then return 'RLNoRoom' end
 local here=R.RoomOf(u);if here==rm then return nil,{room=rm.id} end
 if rm.pw~='' and tostring(args.pw or '')~=rm.pw then return 'RLPassword' end
 if count(rm.seats)>=rm.max then return 'RLRoomFull' end
 local a=S.Account(p);if not (a and a.opened) then return 'BankNoAccount' end
 if here then R.Leave(p) end
 return R.Sit(p,rm)
end
-- out of the room: in a game they are out (their stake stays in the pot); nobody left = the room closes
function R.Unseat(rm,u,t)
 if not rm.seats[u] then return end
 local g=rm.game
 if g and not g.done and g.players[u] and not g.players[u].out then
  local pl=g.players[u];pl.out=true;pl.left=true;pl.n=0;pl.dice={}
  local a=account(u);if a then a.dcOpen=nil end
  if g.cur==u then g.cur=R.NextAlive(g,u) end
 end
 rm.seats[u]=nil;rm.dirty=true
 if rm.owner==u then for v in pairs(rm.seats) do rm.owner=v;break end end
 if g and not g.done then R.Check(rm,t or ms()) end
 if count(rm.seats)==0 then R.Close(rm) end
end
function R.Close(rm)
 local g=rm.game
 if g and not g.done then
  local last=nil;for _,u in ipairs(g.order) do if not g.players[u].out then last=u end end
  if last then local a=account(last);if a then a.bal=(tonumber(a.bal) or 0)+g.pot end
  else for u,pl in pairs(g.players) do local a=account(u);if a and a.dcOpen then a.bal=(tonumber(a.bal) or 0)+a.dcOpen;a.dcOpen=nil end end end
  for u in pairs(g.players) do local a=account(u);if a then a.dcOpen=nil end end
  g.done=true
 end
 R.rooms[rm.id]=nil
end
function R.Leave(p)
 local u=user(p);local rm=R.RoomOf(u);if not rm then return nil,{} end
 R.Unseat(rm,u,ms());local a=account(u)
 return nil,{left=rm.id,bal=a and a.bal}
end
----------------------------------------------------------------------------
-- a game
----------------------------------------------------------------------------
local function bySeat(rm,pred)
 local list={};for u,s in pairs(rm.seats) do if not pred or pred(u,s) then list[#list+1]={u=u,pos=s.pos} end end
 table.sort(list,function(a,b) return a.pos<b.pos end)
 local out={};for _,e in ipairs(list) do out[#out+1]=e.u end;return out
end
local function canPay(rm) return function(u,s) local a=account(u);return not s.gone and a and a.opened and (tonumber(a.bal) or 0)>=rm.stake end end
function R.MaybeStart(rm,t)
 if rm.phase~='wait' then return end
 if #bySeat(rm,canPay(rm))>=2 then if not rm.startAt then rm.startAt=t+D.START_MS;rm.dirty=true end
 elseif rm.startAt then rm.startAt=nil;rm.dirty=true end
end
function R.NextAlive(g,u)
 local o=g.order;local i0=0;for i,v in ipairs(o) do if v==u then i0=i end end
 for k=1,#o do local v=o[((i0+k-1)-math.floor((i0+k-1)/#o)*#o)+1];if not g.players[v].out then return v end end
 return nil
end
local function alive(g) local n,last=0,nil;for _,u in ipairs(g.order) do if not g.players[u].out then n=n+1;last=u end end;return n,last end
local function totalDice(g) local n=0;for _,pl in pairs(g.players) do if not pl.out then n=n+pl.n end end;return n end
local function rollAll(g) for _,pl in pairs(g.players) do pl.dice={};if not pl.out then for i=1,pl.n do pl.dice[i]=roll() end end end end
function R.Start(rm,t)
 local order=bySeat(rm,canPay(rm))
 if #order<2 then rm.phase='wait';rm.startAt=nil;return false end
 local g={players={},order=order,pot=0,round=1,done=false,no=rm.gameNo+1}
 for _,u in ipairs(order) do
  local a=account(u);a.bal=a.bal-rm.stake;a.dcOpen=rm.stake;g.pot=g.pot+rm.stake
  g.players[u]={n=D.DICE,dice={},out=false}
  X.Feed(1)   -- one survivor in a game: +1 jackpot
 end
 rollAll(g)
 g.cur=order[S.Rand(#order)+1];g.bid=nil;g.turnEnds=t+R.TurnMs()
 rm.gameNo=g.no;rm.game=g;rm.phase='play';rm.startAt=nil;rm.reveal=nil;rm.result=nil;rm.dirty=true
 return true
end
-- the next survivor's turn, or the end of the game when one is left
function R.Check(rm,t)
 local g=rm.game;if not g or g.done then return end
 local n,last=alive(g)
 if n<=1 then R.Finish(rm,last,t);return end
 if rm.phase=='play' then
  if not g.cur or g.players[g.cur].out then g.cur=R.NextAlive(g,g.cur or g.order[1]) end
  rm.dirty=true
 end
end
function R.Bid(p,args)
 local u=user(p);local rm=R.RoomOf(u);if not rm then return 'RLNoRoom' end
 local g=rm.game;if not g or g.done or rm.phase~='play' then return 'DCNoGame' end
 if g.cur~=u then return 'DCNotTurn' end
 local b={q=whole(args.q),f=whole(args.f)}
 if not D.Higher(b,g.bid,totalDice(g)) then return 'DCBidLow' end
 R.Place(rm,u,b);return nil,{}
end
function R.Place(rm,u,b)
 local g=rm.game
 g.bid={q=b.q,f=b.f,u=u};g.players[u].last={q=b.q,f=b.f}
 g.cur=R.NextAlive(g,u);g.turnEnds=ms()+R.TurnMs();rm.dirty=true
end
function R.Liar(p)
 local u=user(p);local rm=R.RoomOf(u);if not rm then return 'RLNoRoom' end
 local g=rm.game;if not g or g.done or rm.phase~='play' then return 'DCNoGame' end
 if g.cur~=u then return 'DCNotTurn' end
 if not g.bid then return 'DCNoBid' end
 R.Call(rm,u,ms());return nil,{}
end
-- LIAR!: every cup lifted, the loser of the call loses a die
function R.Call(rm,u,t)
 local g=rm.game;local b=g.bid
 local cups={};for v,pl in pairs(g.players) do if not pl.out then cups[v]=pl.dice end end
 local have=D.Count(cups,b.f);local truth=have>=b.q
 local loser=truth and u or b.u
 local shown={};for v,dice in pairs(cups) do local c={};for i,x in ipairs(dice) do c[i]=x end;shown[v]=c end
 local lp=g.players[loser];if lp and not lp.out then lp.n=lp.n-1;if lp.n<=0 then lp.out=true;local a=account(loser);if a then a.dcOpen=nil end end end
 rm.reveal={bid={q=b.q,f=b.f,u=b.u},caller=u,count=have,truth=truth,loser=loser,cups=shown,out=lp and lp.out or nil}
 rm.phase='reveal';rm.endsAt=t+D.REVEAL_MS;g.cur=nil;rm.dirty=true
end
function R.Finish(rm,u,t)
 local g=rm.game;g.done=true;g.cur=nil
 if u then local a=account(u);if a then a.bal=(tonumber(a.bal) or 0)+g.pot end end
 for v,pl in pairs(g.players) do
  local a=account(v)
  if a then a.dcOpen=nil;if X.Log then X.Log(a,'dice',(v==u and g.pot or 0)-rm.stake) end end
 end
 rm.result={winner=u,pot=g.pot,name=u and rm.seats[u] and rm.seats[u].n or u}
 rm.phase='result';rm.endsAt=t+D.RESULT_MS;rm.dirty=true
end
function R.Timeout(rm,t)
 local g=rm.game;local u=g.cur;if not u then return end
 local nb=D.Next(g.bid,totalDice(g))
 g.players[u].timedOut=true
 if nb then R.Place(rm,u,nb) else R.Call(rm,u,t) end
end
function R.Step(rm,t)
 local g=rm.game
 if rm.phase=='wait' then
  R.MaybeStart(rm,t)
  if rm.startAt and t>=rm.startAt then R.Start(rm,t) end
 elseif rm.phase=='play' and g and not g.done then
  local u=g.cur
  if u then local s=rm.seats[u];if (s and s.gone) or t>=(g.turnEnds or 0) then R.Timeout(rm,t) end end
 elseif rm.phase=='reveal' and g and t>=(rm.endsAt or 0) then
  local n,last=alive(g)
  if n<=1 then R.Finish(rm,last,t) else
   -- the next roll: the loser of the call starts (the next survivor when they are out)
   local loser=rm.reveal and rm.reveal.loser
   rollAll(g);g.round=g.round+1;g.bid=nil;for _,pl in pairs(g.players) do pl.last=nil end
   g.cur=(loser and not g.players[loser].out) and loser or R.NextAlive(g,loser or g.order[1])
   g.turnEnds=t+R.TurnMs();rm.phase='play';rm.reveal=nil;rm.dirty=true
  end
 elseif rm.phase=='result' and t>=(rm.endsAt or 0) then
  rm.phase='wait';rm.game=nil;rm.result=nil;rm.reveal=nil;rm.startAt=nil;rm.dirty=true
  R.MaybeStart(rm,t)
 end
end
----------------------------------------------------------------------------
-- what each survivor's PDA is sent: their own dice, everyone's only when the cups are lifted
----------------------------------------------------------------------------
function R.View(rm,t,me)
 local g=rm.game;local seats={}
 for u,s in pairs(rm.seats) do
  local pl=g and g.players[u]
  local e={u=u,n=s.n,pos=s.pos,look=s.look,gone=s.gone and true or nil}
  if pl then e.inGame=true;e.nd=pl.n;e.out=pl.out or nil;e.last=pl.last;if u==me and not g.done then e.dice=pl.dice end end
  seats[#seats+1]=e
 end
 table.sort(seats,function(a,b) return a.pos<b.pos end)
 local v={id=rm.id,name=rm.name,max=rm.max,owner=rm.owner,lock=rm.pw~='',phase=rm.phase,now=t,startAt=rm.startAt,endsAt=rm.endsAt,
  seats=seats,stake=rm.stake,turn=R.TurnMs(),gameNo=rm.gameNo}
 if g then v.pot=g.pot;v.bid=g.bid;v.cur=g.cur;v.turnEnds=g.turnEnds;v.total=totalDice(g);v.round=g.round end
 if rm.reveal then v.reveal=rm.reveal end
 if rm.result then v.result=rm.result end
 return v
end
function R.List()
 local out={}
 for id,rm in pairs(R.rooms) do out[#out+1]={id=id,name=rm.name,n=count(rm.seats),max=rm.max,lock=rm.pw~='',phase=rm.phase,stake=rm.stake,owner=rm.seats[rm.owner] and rm.seats[rm.owner].n or rm.owner} end
 table.sort(out,function(a,b) return a.id<b.id end)
 return out
end
local lastSend=0
function R.Tick()
 if isClient and isClient() then return end
 if count(R.rooms)==0 then return end
 local t=ms();local on=nil
 local ids={};for id in pairs(R.rooms) do ids[#ids+1]=id end
 for _,id in ipairs(ids) do local rm=R.rooms[id]
  if rm and not single() then
   on=on or online()
   local us={};for u in pairs(rm.seats) do us[#us+1]=u end
   for _,u in ipairs(us) do local s=rm.seats[u]
    if s then if on[u] then if s.gone then s.gone=nil;rm.dirty=true end elseif not s.gone then s.gone=t;rm.dirty=true elseif t-s.gone>R.GONE_MS then R.Unseat(rm,u,t) end end
   end
  end
  rm=R.rooms[id]
  if rm then R.Step(rm,t) end
 end
 if t-lastSend<R.SEND_MS then return end
 lastSend=t;on=on or online()
 for _,rm in pairs(R.rooms) do
  if rm.dirty then rm.dirty=false;for u in pairs(rm.seats) do local p=on[u];if p then send(p,'Room',R.View(rm,t,u)) end end end
 end
end
----------------------------------------------------------------------------
-- commands
----------------------------------------------------------------------------
local rate={}
function R.Handle(p,cmd,args)
 if not p then return end
 args=type(args)=='table' and args or {}
 local u=user(p);local t=ms();local l=rate[u]
 if l and t-l.at<1000 then l.n=l.n+1;if l.n>R.RATE then return end else rate[u]={at=t,n=1} end
 local e,info
 if not S.Enabled() then e='FeatureDisabled'
 elseif cmd=='List' then send(p,'Rooms',{rooms=R.List(),minStake=R.MinStake(),maxStake=R.MaxStake(),maxp=R.MaxPlayers(),on=R.On(),room=(R.RoomOf(u) or {}).id});return
 elseif cmd=='Create' then e,info=R.Create(p,args)
 elseif cmd=='Join' then e,info=R.Join(p,args)
 elseif cmd=='Leave' then e,info=R.Leave(p)
 elseif cmd=='Bid' then e,info=R.Bid(p,args)
 elseif cmd=='Liar' then e,info=R.Liar(p)
 else return end
 send(p,'Result',{op=cmd,ok=e==nil,code=e,info=info})
 local rm=R.RoomOf(u)
 if rm then rm.dirty=true;if cmd=='Create' or cmd=='Join' then send(p,'Room',R.View(rm,t,u)) end end
end
if Events and Events.OnClientCommand then
 Events.OnClientCommand.Add(function(module,command,p,args) if module==R.MODULE then R.Handle(p,command,args) end end)
end
-- stakes of games that ended with the world (a restart, quitting single player) go back to their accounts
function R.Orphans()
 if isClient and isClient() then return 0 end
 local d=S.Data();local n=0
 for u,a in pairs(d.users or {}) do
  local v=type(a)=='table' and tonumber(a.dcOpen) or nil
  if v and v>0 and not R.RoomOf(u) then a.bal=(tonumber(a.bal) or 0)+math.floor(v);a.dcOpen=nil;n=n+1 end
 end
 if n>0 then print('[PRPGE Dice] stakes of '..n..' survivor(s) left in dice games back to their accounts') end
 return n
end
if Events then
 if Events.OnGameStart then Events.OnGameStart.Add(function() pcall(R.Orphans) end) end
 if Events.OnServerStarted then Events.OnServerStarted.Add(function() pcall(R.Orphans) end) end
end
PRPGE_SP_Dice=function(p,cmd,args) if not single() then return false end;R.Handle(p,cmd,args);return true end
do local okT,Tick=pcall(require,'PRPGE_Tick');if okT and type(Tick)=='table' and Tick.Add then Tick.Add(R.Tick,15,'Dice') end end
local snap=S.Snapshot
S.Snapshot=function(p,...)
 local out=snap(p,...)
 if type(out)=='table' and type(out.casino)=='table' then out.casino.dice={on=R.On(),minStake=R.MinStake(),maxStake=R.MaxStake(),maxp=R.MaxPlayers()} end
 return out
end
PRPGE_BankDice=R
return R
