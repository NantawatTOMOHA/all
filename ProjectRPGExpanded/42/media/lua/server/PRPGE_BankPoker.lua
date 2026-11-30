-- Survivor PDA 1.0.12 (user): POKER NIGHT of the LUCKY SURVIVOR casino - No-Limit Texas Hold'em between survivors,
-- decided on the server (single player: the same code on the player's game). Module PRPGEPoker.
--   rooms     like the roulette: a name, an optional password, 2..BankPokerMaxPlayers seats; a room with nobody in it
--             closes at once (user). A survivor sits with a BUY-IN from the bank account (BankPokerMinBuy ..
--             BankPokerMaxBuy) and gets what is left of it back when leaving; chips only move between the players.
--   a hand    at least two survivors with chips: the dealer button moves one seat, the small and big blind are posted
--             (BankPokerBigBlind, the small blind half; heads-up the dealer is the small blind and acts first before
--             the flop), two cards each, betting before the flop, after the flop (3 cards), the turn and the river,
--             then the showdown: the best five of seven cards win each pot (side pots for all-in survivors, split
--             pots shared, an odd chip to the first winner left of the dealer). A hand everyone else folded is won
--             at once without showing cards. Everyone all in: the board is dealt out card by card.
--   betting   fold / check (nothing to call) / call / bet or raise TO an amount: a raise is at least the last raise
--             (at least the big blind); an all-in smaller than that does not open the betting again for survivors
--             who already acted. BankPokerTurnSeconds to act, then a check (or a fold when there is something to
--             call). A survivor away from the server folds on their turn and leaves the room after GONE_MS.
--   money     the buy-in leaves the account at once (a.pkOpen keeps the chips at the table so a restart gives them
--             back); every hand's result is in the bank's history ('poker'); every survivor dealt a hand adds $1 to
--             the casino jackpot. Cards of other survivors are never sent before the showdown.
if isClient and isClient() then return {} end
local S=require 'PRPGE_BankServer'
local X=require 'PRPGE_BankCasino'
local D=require 'PRPGE_PokerData'
local R={MODULE='PRPGEPoker',rooms={},seq=0,MAX_ROOMS=24,GONE_MS=20000,SEND_MS=250,RATE=12}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function ms() local ok,v=pcall(getTimestampMs);return ok and tonumber(v) or 0 end
local function cfg(key,default) local ok,v=pcall(function() return require('PRPGE_Settings').Get(key) end);if ok and v~=nil then return v end;return default end
local function num(key,default,lo,hi) local v=tonumber(cfg(key,default));if not v or v~=v then v=default end;return math.max(lo,math.min(hi,v)) end
function R.On() if S.PartOn and not S.PartOn('poker') then return false end;return true end
function R.BB() return math.floor(num('BankPokerBigBlind',20,2,1000000)) end
function R.SB() return math.max(1,math.floor(R.BB()/2)) end
function R.MinBuy() return math.max(R.BB(),math.floor(num('BankPokerMinBuy',400,1,100000000))) end
function R.MaxBuy() return math.max(R.MinBuy(),math.floor(num('BankPokerMaxBuy',4000,1,100000000))) end
function R.MaxPlayers() return math.floor(num('BankPokerMaxPlayers',6,2,D.SEATS_MAX)) end
function R.TurnMs() return math.floor(num('BankPokerTurnSeconds',30,10,120))*1000 end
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
----------------------------------------------------------------------------
-- chips at the table, kept in the account (a.pkOpen = the stack + what is in this hand's pot) for a restart
----------------------------------------------------------------------------
local function syncOpen(rm,u)
 local a=account(u);if not a then return end
 local s=rm.seats[u];local h=rm.hand;local pl=h and not h.done and h.players[u]
 local v=(s and s.stack or 0)+(pl and pl.total or 0)
 if v>0 then a.pkOpen=v else a.pkOpen=nil end
end
local function toBank(u,amt,rm)
 amt=whole(amt);if amt<=0 then return end
 local a=account(u);if a then a.bal=(tonumber(a.bal) or 0)+amt end
end
----------------------------------------------------------------------------
-- rooms and seats
----------------------------------------------------------------------------
function R.RoomOf(u) for _,rm in pairs(R.rooms) do if rm.seats[u] then return rm end end end
local function freePos(rm) local used={};for _,s in pairs(rm.seats) do used[s.pos]=true end;for i=1,rm.max do if not used[i] then return i end end end
function R.Create(p,args)
 local u=user(p);if u=='' then return 'BankFailed' end
 if not R.On() then return 'PKOff' end
 if R.RoomOf(u) then return 'RLInRoom' end
 if count(R.rooms)>=R.MAX_ROOMS then return 'RLFull' end
 local name=clean(args.name,24);if name:gsub('%s','')=='' then name=S.Name(p) end
 local want=whole(args.max);if want<2 then want=R.MaxPlayers() end
 R.seq=R.seq+1;local id='p'..R.seq
 local rm={id=id,name=name,pw=clean(args.pw,16),max=math.max(2,math.min(R.MaxPlayers(),want)),owner=u,seats={},phase='wait',dealer=0,handNo=0,log={}}
 local e,info=R.Sit(p,rm,args.buy)
 if e then return e end
 R.rooms[id]=rm
 return nil,info
end
function R.Sit(p,rm,buy)
 local u=user(p)
 local a=S.Account(p);if not (a and a.opened) then return 'BankNoAccount' end
 buy=whole(buy);if buy<=0 then buy=R.MinBuy() end
 buy=math.max(R.MinBuy(),math.min(R.MaxBuy(),buy))
 if (tonumber(a.bal) or 0)<buy then return 'PKNoBuyIn' end
 local pos=freePos(rm);if not pos then return 'RLRoomFull' end
 a.bal=a.bal-buy
 rm.seats[u]={n=S.Name(p),pos=pos,stack=buy,look=look(p),at=ms(),buy=buy}
 syncOpen(rm,u);rm.dirty=true
 if rm.phase=='wait' then R.MaybeStart(rm,ms()) end
 return nil,{room=rm.id,bal=a.bal}
end
function R.Join(p,args)
 local u=user(p);if u=='' then return 'BankFailed' end
 if not R.On() then return 'PKOff' end
 local rm=R.rooms[tostring(args.id or '')];if not rm then return 'RLNoRoom' end
 local here=R.RoomOf(u);if here==rm then return nil,{room=rm.id} end
 if rm.pw~='' and tostring(args.pw or '')~=rm.pw then return 'RLPassword' end
 if count(rm.seats)>=rm.max then return 'RLRoomFull' end
 if here then R.Leave(p) end
 return R.Sit(p,rm,args.buy)
end
-- out of the room: a hand still played is folded (the chips already in the pot stay there), the stack goes back
function R.Unseat(rm,u,t)
 local s=rm.seats[u];if not s then return 0 end
 local h=rm.hand
 if h and not h.done and h.players[u] and not h.players[u].folded then
  h.players[u].folded=true;h.players[u].left=true;h.players[u].last='fold'
  if h.cur==u then h.cur=nil end
 end
 local back=s.stack or 0
 rm.seats[u]=nil;toBank(u,back);syncOpen(rm,u);rm.dirty=true
 if rm.owner==u then for v in pairs(rm.seats) do rm.owner=v;break end end
 if h and not h.done then R.Advance(rm,t or ms(),u) end
 if count(rm.seats)==0 then R.Close(rm) end
 return back
end
-- a room nobody sits in ends (user): a pot still open goes to the last survivor in the hand (all others left = folded)
function R.Close(rm)
 local h=rm.hand
 if h and not h.done then
  local live={};for u,pl in pairs(h.players) do if not pl.folded then live[#live+1]=u end end
  local total=0;for _,pl in pairs(h.players) do total=total+(pl.total or 0) end
  if #live>=1 then toBank(live[1],total) else for u,pl in pairs(h.players) do toBank(u,pl.total or 0) end end
  h.done=true
 end
 for u in pairs(rm.seats) do local s=rm.seats[u];toBank(u,s.stack or 0);rm.seats[u]=nil;local a=account(u);if a then a.pkOpen=nil end end
 R.rooms[rm.id]=nil
end
function R.Leave(p)
 local u=user(p);local rm=R.RoomOf(u);if not rm then return nil,{} end
 local back=R.Unseat(rm,u,ms());local a=account(u)
 return nil,{left=rm.id,back=back,bal=a and a.bal}
end
-- more chips from the bank between hands (up to the buy-in limit)
function R.TopUp(p,args)
 local u=user(p);local rm=R.RoomOf(u);if not rm then return 'RLNoRoom' end
 local s=rm.seats[u];local h=rm.hand
 if h and not h.done and h.players[u] and not h.players[u].folded then return 'PKInHand' end
 local a=S.Account(p);if not (a and a.opened) then return 'BankNoAccount' end
 local room=R.MaxBuy()-(s.stack or 0);local amt=math.min(room,whole(args.amt))
 if amt<=0 then return 'PKTopMax' end
 if (tonumber(a.bal) or 0)<amt then return 'BankNoFunds' end
 a.bal=a.bal-amt;s.stack=(s.stack or 0)+amt;syncOpen(rm,u);rm.dirty=true
 if rm.phase=='wait' then R.MaybeStart(rm,ms()) end
 return nil,{bal=a.bal,stack=s.stack}
end
----------------------------------------------------------------------------
-- a hand
----------------------------------------------------------------------------
-- the seated survivors who can be dealt, in seat order starting after seat 'after'
local function ring(rm,after,pred)
 local list={}
 for u,s in pairs(rm.seats) do if not pred or pred(u,s) then list[#list+1]={u=u,pos=s.pos} end end
 table.sort(list,function(a,b) local x=(a.pos-after-1)-math.floor((a.pos-after-1)/rm.max)*rm.max;local y=(b.pos-after-1)-math.floor((b.pos-after-1)/rm.max)*rm.max;return x<y end)
 local out={};for _,e in ipairs(list) do out[#out+1]=e.u end
 return out
end
local function dealable(rm) return function(u,s) return (s.stack or 0)>0 and not s.gone end end
function R.MaybeStart(rm,t)
 if rm.phase~='wait' then return end
 if #ring(rm,0,dealable(rm))>=2 then if not rm.startAt then rm.startAt=t+D.START_MS;rm.dirty=true end else if rm.startAt then rm.startAt=nil;rm.dirty=true end end
end
local function put(rm,h,u,amt)
 local s=rm.seats[u];local pl=h.players[u];amt=math.max(0,math.min(amt,s and s.stack or 0))
 if s then s.stack=s.stack-amt end
 pl.bet=pl.bet+amt;pl.total=pl.total+amt
 if s and s.stack<=0 then pl.allin=true end
 return amt
end
function R.Deal(rm,t)
 local order=ring(rm,rm.dealer,dealable(rm))
 if #order<2 then rm.phase='wait';rm.startAt=nil;return false end
 -- the button: the next dealt seat after the last dealer
 local dealerU=order[1];rm.dealer=rm.seats[dealerU].pos   -- (the ring starts after the old dealer: its first seat is the new one)
 order=ring(rm,rm.dealer,dealable(rm))   -- now starting left of the new dealer; the dealer is last
 local h={deck=D.Deck(function(n) return S.Rand(n) end),top=0,board={},players={},order=order,street='pre',done=false,no=rm.handNo+1}
 rm.handNo=h.no;rm.hand=h;rm.phase='play';rm.startAt=nil;rm.result=nil
 local function draw() h.top=h.top+1;return h.deck[h.top] end
 for _,u in ipairs(order) do h.players[u]={pos=rm.seats[u].pos,cards={},bet=0,total=0,folded=false,allin=false,acted=false,fullOK=true,start=rm.seats[u].stack} end
 for _=1,2 do for _,u in ipairs(order) do table.insert(h.players[u].cards,draw()) end end
 h.draw=draw
 local sbU,bbU
 if #order==2 then sbU=order[2];bbU=order[1] else sbU=order[1];bbU=order[2] end   -- heads-up: the dealer (last) posts the small blind
 h.sb,h.bb=sbU,bbU;h.dealerU=order[#order]
 put(rm,h,sbU,R.SB());h.players[sbU].last='sb'
 put(rm,h,bbU,R.BB());h.players[bbU].last='bb'
 h.curBet=R.BB();h.minRaise=R.BB()
 for _,u in ipairs(order) do X.Feed(1);syncOpen(rm,u) end   -- each survivor dealt a hand: +1 jackpot
 -- first to act before the flop: left of the big blind (heads-up: the dealer / small blind)
 h.cur=R.NextFrom(h,bbU)
 h.turnEnds=t+R.TurnMs()
 rm.dirty=true
 if not h.cur then R.Advance(rm,t) end
 return true
end
-- the next survivor who can act (not folded, not all in), after u in the hand's order
function R.NextFrom(h,u)
 local o=h.order;local i0=0;for i,v in ipairs(o) do if v==u then i0=i end end
 for k=1,#o do local v=o[((i0+k-1)-math.floor((i0+k-1)/#o)*#o)+1];local pl=h.players[v];if not pl.folded and not pl.allin then return v end end
 return nil
end
local function live(h) local n,last=0,nil;for u,pl in pairs(h.players) do if not pl.folded then n=n+1;last=u end end;return n,last end
local function canAct(h) local n=0;for _,pl in pairs(h.players) do if not pl.folded and not pl.allin then n=n+1 end end;return n end
local function roundDone(h)
 for _,pl in pairs(h.players) do if not pl.folded and not pl.allin then if not pl.acted or pl.bet<h.curBet then return false end end end
 return true
end
local function nextStreet(rm,h)
 for _,pl in pairs(h.players) do pl.bet=0;if not pl.folded and not pl.allin then pl.acted=false;pl.fullOK=true;pl.last=nil end end
 h.curBet=0;h.minRaise=R.BB()
 if h.street=='pre' then h.street='flop';for _=1,3 do h.board[#h.board+1]=h.draw() end
 elseif h.street=='flop' then h.street='turn';h.board[#h.board+1]=h.draw()
 elseif h.street=='turn' then h.street='river';h.board[#h.board+1]=h.draw()
 else h.street='show' end
end
-- after every action (and a survivor leaving): the next to act, the next street, the run-out or the end of the hand
function R.Advance(rm,t,who)
 local h=rm.hand;if not h or h.done then return end
 local n,last=live(h)
 if n<=1 then R.Win(rm,last,t);return end
 if h.cur and not h.players[h.cur].folded and not h.players[h.cur].allin and not (h.players[h.cur].acted and h.players[h.cur].bet>=h.curBet) then rm.dirty=true;return end
 if not roundDone(h) then
  h.cur=R.NextFrom(h,who or h.cur or h.dealerU)
  -- (a survivor who still owes the bet / has not acted)
  local guard=0
  while h.cur and guard<10 do local pl=h.players[h.cur];if not pl.acted or pl.bet<h.curBet then break end;h.cur=R.NextFrom(h,h.cur);guard=guard+1 end
  h.turnEnds=t+R.TurnMs();rm.dirty=true;return
 end
 -- the betting round is over
 if canAct(h)<=1 then
  -- everyone (or all but one) all in: the board dealt out card by card, then the showdown
  rm.phase='run';h.cur=nil;h.stepAt=t+D.STEP_MS;rm.dirty=true;return
 end
 nextStreet(rm,h)
 if h.street=='show' then R.Showdown(rm,t);return end
 h.cur=R.NextFrom(h,h.dealerU);h.turnEnds=t+R.TurnMs();rm.dirty=true
end
-- a survivor's action; refused when it is not their turn or the rules do not allow it
function R.Act(p,args)
 local u=user(p);local rm=R.RoomOf(u);if not rm then return 'RLNoRoom' end
 local h=rm.hand;if not h or h.done or rm.phase~='play' then return 'PKNoHand' end
 if h.cur~=u then return 'PKNotTurn' end
 local pl=h.players[u];local s=rm.seats[u]
 local a=tostring(args.a or '');local toCall=math.max(0,h.curBet-pl.bet)
 if a=='fold' then pl.folded=true;pl.last='fold'
 elseif a=='check' then if toCall>0 then return 'PKCantCheck' end;pl.last='check'
 elseif a=='call' then
  if toCall<=0 then pl.last='check' else local got=put(rm,h,u,toCall);pl.last=pl.allin and 'allin' or 'call';pl.lastAmt=got end
 elseif a=='raise' or a=='allin' then
  local prev=h.curBet
  local to=(a=='allin') and (pl.bet+s.stack) or whole(args.to)
  local most=pl.bet+s.stack
  if to>most then return 'PKNoChips' end
  if to<=h.curBet then if a=='allin' and to>pl.bet then local got=put(rm,h,u,to-pl.bet);pl.last='allin';pl.lastAmt=got;pl.acted=true;pl.fullOK=false;R.After(rm,u);return nil,{} end;return 'PKRaiseLow' end
  if not pl.fullOK then return 'PKNoReraise' end
  local size=to-h.curBet
  if size<h.minRaise and to<most then return 'PKRaiseLow' end
  put(rm,h,u,to-pl.bet)
  if size>=h.minRaise then
   h.minRaise=size
   for v,o in pairs(h.players) do if v~=u and not o.folded and not o.allin then o.acted=false;o.fullOK=true end end
  else
   for v,o in pairs(h.players) do if v~=u and not o.folded and not o.allin then o.acted=false end end   -- a short all-in: a call is owed, no new raise
  end
  h.curBet=to;pl.last=pl.allin and 'allin' or (prev==0 and 'bet' or 'raise');pl.lastAmt=to
 else return 'PKBadAction' end
 pl.acted=true;pl.fullOK=false
 R.After(rm,u)
 return nil,{}
end
function R.After(rm,u)
 syncOpen(rm,u);rm.dirty=true
 R.Advance(rm,ms(),u)
end
-- everyone else folded: the pot to the last one, no cards shown
function R.Win(rm,u,t)
 local h=rm.hand;local total=0;for _,pl in pairs(h.players) do total=total+(pl.total or 0) end
 local res={pots={{amt=total,win={u},each=total}},show=false}
 R.Pay(rm,u,total)
 R.Finish(rm,res,t)
end
function R.Pay(rm,u,amt)
 if amt<=0 then return end
 local s=rm.seats[u];if s then s.stack=(s.stack or 0)+amt else toBank(u,amt) end
 local h=rm.hand;if h and h.players[u] then h.players[u].won=(h.players[u].won or 0)+amt end
end
function R.Showdown(rm,t)
 local h=rm.hand
 while #h.board<5 do h.board[#h.board+1]=h.draw() end
 local bets,liveS={},{}
 for u,pl in pairs(h.players) do bets[u]=pl.total or 0;if not pl.folded then liveS[u]=true end end
 local best={}
 for u in pairs(liveS) do local c={h.players[u].cards[1],h.players[u].cards[2]};for _,b in ipairs(h.board) do c[#c+1]=b end;best[u]=D.Eval(c);h.players[u].rank=best[u] end
 local res={pots={},show=true}
 for _,pot in ipairs(D.Pots(bets,liveS)) do
  local win={};local top=nil
  for u in pairs(pot.who) do
   local c=top and D.Compare(best[u],top) or 1
   if c>0 then win={u};top=best[u] elseif c==0 then win[#win+1]=u end
  end
  if #win==0 then   -- (D.Pots gives every pot a survivor still in; just in case: the first one in the hand)
   for _,u in ipairs(h.order) do if liveS[u] then R.Pay(rm,u,pot.amt);break end end
  else
   -- the order left of the dealer for the odd chip
   local ordered={};for _,u in ipairs(h.order) do for _,w in ipairs(win) do if w==u then ordered[#ordered+1]=u end end end
   local each=math.floor(pot.amt/#ordered);local odd=pot.amt-each*#ordered
   for i,u in ipairs(ordered) do R.Pay(rm,u,each+(i<=odd and 1 or 0)) end
   res.pots[#res.pots+1]={amt=pot.amt,win=ordered,each=each,cat=top and top[1] or 0}
  end
 end
 R.Finish(rm,res,t)
end
function R.Finish(rm,res,t)
 local h=rm.hand;h.done=true;h.cur=nil;rm.phase='result';rm.result=res;rm.endsAt=t+D.RESULT_MS
 -- the bank's history: every survivor's result of the hand
 for u,pl in pairs(h.players) do
  local net=(pl.won or 0)-(pl.total or 0)
  local a=account(u);if a and X.Log and (pl.total or 0)>0 then X.Log(a,'poker',net) end
  syncOpen(rm,u)
 end
 table.insert(rm.log,1,{no=h.no,win=res.pots[1] and res.pots[1].win or {},amt=res.pots[1] and res.pots[1].amt or 0})
 while #rm.log>6 do table.remove(rm.log) end
 rm.dirty=true
end
-- a turn not taken in time: a check, or a fold when there is something to call
function R.Timeout(rm,t)
 local h=rm.hand;local u=h.cur;if not u then return end
 local pl=h.players[u];local toCall=math.max(0,h.curBet-pl.bet)
 if toCall>0 then pl.folded=true;pl.last='fold' else pl.last='check' end
 pl.acted=true;pl.fullOK=false;pl.timedOut=true
 R.After(rm,u)
end
function R.Step(rm,t)
 local h=rm.hand
 if rm.phase=='wait' then
  R.MaybeStart(rm,t)
  if rm.startAt and t>=rm.startAt then R.Deal(rm,t) end
 elseif rm.phase=='play' and h and not h.done then
  local u=h.cur
  if u then local s=rm.seats[u];if (s and s.gone) or t>=(h.turnEnds or 0) then R.Timeout(rm,t) end end
 elseif rm.phase=='run' and h and not h.done then
  if t>=(h.stepAt or 0) then
   if #h.board>=5 then R.Showdown(rm,t) else nextStreet(rm,h);if h.street=='show' then R.Showdown(rm,t) else h.stepAt=t+D.STEP_MS;rm.dirty=true end end
  end
 elseif rm.phase=='result' and t>=(rm.endsAt or 0) then
  rm.phase='wait';rm.hand=nil;rm.result=nil;rm.startAt=nil;rm.dirty=true
  R.MaybeStart(rm,t)
 end
end
----------------------------------------------------------------------------
-- what each survivor's PDA is sent: their own cards, the others' only at a showdown
----------------------------------------------------------------------------
function R.View(rm,t,me)
 local h=rm.hand;local seats={}
 local show=rm.result and rm.result.show
 for u,s in pairs(rm.seats) do
  local pl=h and h.players[u]
  local e={u=u,n=s.n,pos=s.pos,stack=s.stack,look=s.look,gone=s.gone and true or nil}
  if pl then
   e.inHand=true;e.bet=pl.bet;e.total=pl.total;e.folded=pl.folded or nil;e.allin=pl.allin or nil;e.last=pl.last;e.lastAmt=pl.lastAmt;e.won=pl.won
   if u==me or (show and not pl.folded) then e.cards=pl.cards end
   if show and pl.rank then e.cat=pl.rank[1] end
  end
  seats[#seats+1]=e
 end
 table.sort(seats,function(a,b) return a.pos<b.pos end)
 local v={id=rm.id,name=rm.name,max=rm.max,owner=rm.owner,lock=rm.pw~='',phase=rm.phase,now=t,startAt=rm.startAt,endsAt=rm.endsAt,
  seats=seats,bb=R.BB(),sb=R.SB(),minBuy=R.MinBuy(),maxBuy=R.MaxBuy(),turn=R.TurnMs(),handNo=rm.handNo,log=rm.log,dealer=rm.dealer}
 if h then
  local pot=0;for _,pl in pairs(h.players) do pot=pot+(pl.total or 0) end
  v.board=h.board;v.street=h.street;v.cur=h.cur;v.turnEnds=h.turnEnds;v.curBet=h.curBet;v.minRaise=h.minRaise;v.pot=pot
  v.sbU=h.sb;v.bbU=h.bb;v.dealerU=h.dealerU
  local pl=h.players[me]
  if pl and h.cur==me then v.toCall=math.max(0,h.curBet-pl.bet);v.canRaise=pl.fullOK and true or nil;v.minTo=h.curBet+h.minRaise end
 end
 if rm.result then v.result=rm.result end
 return v
end
function R.List()
 local out={}
 for id,rm in pairs(R.rooms) do out[#out+1]={id=id,name=rm.name,n=count(rm.seats),max=rm.max,lock=rm.pw~='',phase=rm.phase,owner=rm.seats[rm.owner] and rm.seats[rm.owner].n or rm.owner} end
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
  if rm.dirty then
   rm.dirty=false
   for u in pairs(rm.seats) do local p=on[u];if p then send(p,'Room',R.View(rm,t,u)) end end
  end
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
 elseif cmd=='List' then send(p,'Rooms',{rooms=R.List(),bb=R.BB(),minBuy=R.MinBuy(),maxBuy=R.MaxBuy(),maxp=R.MaxPlayers(),on=R.On(),room=(R.RoomOf(u) or {}).id});return
 elseif cmd=='Create' then e,info=R.Create(p,args)
 elseif cmd=='Join' then e,info=R.Join(p,args)
 elseif cmd=='Leave' then e,info=R.Leave(p)
 elseif cmd=='Act' then e,info=R.Act(p,args)
 elseif cmd=='TopUp' then e,info=R.TopUp(p,args)
 else return end
 send(p,'Result',{op=cmd,ok=e==nil,code=e,info=info})
 local rm=R.RoomOf(u)
 if rm then rm.dirty=true;if cmd=='Create' or cmd=='Join' then send(p,'Room',R.View(rm,t,u)) end end
end
if Events and Events.OnClientCommand then
 Events.OnClientCommand.Add(function(module,command,p,args) if module==R.MODULE then R.Handle(p,command,args) end end)
end
-- chips left at a table when the world stopped (a restart, quitting single player) go back to their accounts
function R.Orphans()
 if isClient and isClient() then return 0 end
 local d=S.Data();local n=0
 for u,a in pairs(d.users or {}) do
  local v=type(a)=='table' and tonumber(a.pkOpen) or nil
  if v and v>0 and not R.RoomOf(u) then a.bal=(tonumber(a.bal) or 0)+math.floor(v);a.pkOpen=nil;n=n+1 end
 end
 if n>0 then print('[PRPGE Poker] chips of '..n..' survivor(s) left at poker tables back to their accounts') end
 return n
end
if Events then
 if Events.OnGameStart then Events.OnGameStart.Add(function() pcall(R.Orphans) end) end
 if Events.OnServerStarted then Events.OnServerStarted.Add(function() pcall(R.Orphans) end) end
end
PRPGE_SP_Poker=function(p,cmd,args) if not single() then return false end;R.Handle(p,cmd,args);return true end
do local okT,Tick=pcall(require,'PRPGE_Tick');if okT and type(Tick)=='table' and Tick.Add then Tick.Add(R.Tick,15,'Poker') end end
-- the bank page knows the table limits (the casino lobby opens the game)
local snap=S.Snapshot
S.Snapshot=function(p,...)
 local out=snap(p,...)
 if type(out)=='table' and type(out.casino)=='table' then out.casino.poker={on=R.On(),bb=R.BB(),minBuy=R.MinBuy(),maxBuy=R.MaxBuy(),maxp=R.MaxPlayers()} end
 return out
end
PRPGE_BankPoker=R
return R
