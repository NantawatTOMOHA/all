-- Survivor PDA 1.0.12 (user): POKER NIGHT of the LUCKY SURVIVOR casino (Bank > CASINO > LUCKY ONLINE > POKER NIGHT):
-- No-Limit Texas Hold'em between the survivors of a room. The server decides everything (server/PRPGE_BankPoker.lua,
-- module PRPGEPoker); this page shows:
--   * the ROOMS (like the roulette: name, lock, seats, host; JOIN, a password for a locked room; CREATE a room with a
--     name, a password or none and the seats) and the BUY-IN taken from the bank to sit down;
--   * the TABLE: every survivor around an oval felt with their 3D face (their live character when this game has it,
--     else the look the server saved - PRPGE_ContactPortrait), name, chips, the dealer button and blinds, the bet in
--     front of them, their last move, their two cards (yours face up; the others' face down, shown at the showdown),
--     the clock of whoever's turn it is; in the middle the board, the pot and the street; the winners and their hand;
--   * YOUR TURN: FOLD, CHECK / CALL, BET / RAISE TO an amount (- / +, MIN, 1/2 POT, POT, ALL IN), and LEAVE, TOP UP,
--     RULES (how to play).
if isServer and isServer() and not (isClient and isClient()) then return {} end
local CZ=PRPGE_PDACasino;if type(CZ)~='table' then return {} end
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local TC=require 'PRPGE_TradersClient'
local B=require 'PRPGE_PDABank'
local D=require 'PRPGE_PokerData'
local okF,Faces=pcall(require,'PRPGE_ContactPortrait');if not okF or type(Faces)~='table' then Faces=nil end
-- (user) the face only, framed like the player HUD card's portrait (PRPGE_PlayerCard: zoom 21, y offset -0.88)
local FACE={zoom=21,yOffset=-0.88}
-- (user: a face stayed a moment after leaving the room) the faces of this table hidden at once when it is not drawn
local function hideFaces()
 if not Faces or type(Faces.pool)~='table' then return end
 local okP,Pt=pcall(require,'PRPGE_Portrait');if not okP or type(Pt)~='table' or not Pt.Hide then return end
 for s,e in pairs(Faces.pool) do if type(s)=='string' and s:sub(1,3)=='pk:' and e.m then pcall(Pt.Hide,e.m) end end
end
CZ.PokerHideFaces=hideFaces
local U=B.U;local P=PDA.P
local gold,red,green,amber=U.gold,U.red,U.green,U.amber
local line,centre,hit,inside,lh,money,clamp,now,sound=U.line,U.centre,U.hit,U.inside,U.lh,U.money,U.clamp,U.now,U.sound
local function T(k,fb) return TC.T and TC.T(k,fb) or fb end
local function sub(s,k,v) local i,j=string.find(s,'['..k..']',1,true);if i then return s:sub(1,i-1)..tostring(v)..s:sub(j+1) end;return s end
local function cas() return B.state and type(B.state.casino)=='table' and B.state.casino or {} end
local function pc() return cas().poker or {} end
local MODULE='PRPGEPoker'
local Q={list=nil,listAt=-100,view=nil,off=0,ask=nil,maxp=nil,pick=nil,buy=nil,raise=nil,rules=false,seen=0}
CZ.poker=Q
local function ms() local ok,v=pcall(getTimestampMs);return ok and tonumber(v) or 0 end
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function me() local p=U.player and U.player();local ok,u=pcall(function() return p:getUsername() end);return ok and u and tostring(u) or '' end
function CZ.PokerAsk(cmd,args)
 local p=U.player and U.player();if not p then return false end
 args=args or {}
 if single() then return PRPGE_SP_Poker and PRPGE_SP_Poker(p,cmd,args) or false end
 if sendClientCommand then sendClientCommand(p,MODULE,cmd,args);return true end
 return false
end
local ask=CZ.PokerAsk
----------------------------------------------------------------------------
-- what the server sends
----------------------------------------------------------------------------
local function status(code) B.Status(T(tostring(code),tostring(code)),false);sound('Deny') end
local function mySeat(v) v=v or Q.view;local u=me();for _,s in ipairs(v and v.seats or {}) do if s.u==u then return s end end end
Q.HANDLERS={
 Rooms=function(a)
  Q.list=type(a.rooms)=='table' and a.rooms or {};Q.cfg=a
  if not a.room and Q.view then Q.view=nil end
 end,
 Room=function(a)
  local old=Q.view;Q.view=a;Q.off=(tonumber(a.now) or ms())-ms();Q.seen=now()
  -- sounds: new cards, a new move of someone, my turn, the result
  local ob=old and old.board and #old.board or 0;local nb=a.board and #a.board or 0
  if old and old.handNo~=a.handNo and a.phase=='play' then sound('Drop');Q.raise=nil end
  if nb>ob and old and old.handNo==a.handNo then sound('Drop') end
  if a.cur==me() and (not old or old.cur~=me()) then sound('Hover');Q.raise=nil end
  if a.result and not (old and old.result) then
   local mine=false;for _,p in ipairs(a.result.pots or {}) do for _,w in ipairs(p.win or {}) do if w==me() then mine=true end end end
   if mine then sound('SlotWin');B.burst(nil,nil,30,'Coin') end
  end
  if old and type(old.seats)=='table' then
   local was={};for _,s in ipairs(old.seats) do was[s.u]=s.last end
   for _,s in ipairs(a.seats or {}) do if s.last and s.last~=was[s.u] and s.u~=me() then
    if s.last=='fold' then sound('Tap') elseif s.last=='check' then sound('Tap') else sound('RLChipOn') end end end
  end
 end,
 Result=function(a)
  Q.ask=nil;local info=type(a.info)=='table' and a.info or {}
  if not a.ok then status(a.code);return end
  if info.bal and B.state then B.state.bal=info.bal end
  if a.op=='Leave' then Q.view=nil;Q.listAt=-100;Q.rules=false;hideFaces()
  elseif a.op=='Create' or a.op=='Join' then sound('TradeBuy');Q.pick=nil
  elseif a.op=='TopUp' then sound('BankCoin')
  elseif a.op=='Act' then sound('RLChipOn') end
 end,
}
function Q.OnServer(module,command,args)
 if module~=MODULE then return end
 local h=Q.HANDLERS[command];if h then local ok,err=pcall(h,type(args)=='table' and args or {});if not ok then print('[PRPGE Poker] '..tostring(command)..': '..tostring(err)) end end
end
if Events and Events.OnServerCommand then Events.OnServerCommand.Add(Q.OnServer) end
local function left(at) if not at then return 0 end;return math.max(0,((tonumber(at) or 0)-(ms()+Q.off))/1000) end
----------------------------------------------------------------------------
-- small pieces
----------------------------------------------------------------------------
local function goldKey(ui,r,label,fn,on,disabled,mx,my,c)
 c=c or gold;local hov=inside(mx,my,r) and not disabled
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,8,disabled and {.06,.08,.06} or (on and {.10,.34,.16}) or hov and {.10,.28,.14} or {.05,.16,.09},1)
 ui:drawRectBorder(r.x,r.y,r.w,r.h,disabled and .25 or (on or hov) and 1 or .6,c[1],c[2],c[3])
 centre(ui,label,r.x+r.w/2,r.y+(r.h-lh(UIFont.Medium))/2,r.w-10,disabled and {.40,.42,.36} or c,UIFont.Medium)
 if not disabled then hit(ui,r,fn) end
end
local circle
local function disk(ui,x,y,r,c,a)
 if circle==nil then circle=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_Circle.png') or false end
 if circle then ui:drawTextureScaled(circle,x-r,y-r,r*2,r*2,a or 1,c[1],c[2],c[3]) else Skin.Rounded(ui,x-r,y-r,r*2,r*2,r,c,a or 1) end
end
-- an oval from quads (the felt, its rail)
local function oval(ui,cx,cy,rx,ry,c,a)
 local n=40;local TWO=math.pi*2
 for i=0,n-1 do local a1,a2=i/n*TWO,(i+1)/n*TWO
  ui:drawPolygon(nil,cx,cy,cx+math.cos(a1)*rx,cy+math.sin(a1)*ry,cx+math.cos(a2)*rx,cy+math.sin(a2)*ry,cx,cy,c[1],c[2],c[3],a or 1) end
end
local function short(v) v=tonumber(v) or 0;if v>=1000000 then return math.floor(v/100000)/10 ..'M' end;if v>=10000 then return math.floor(v/100)/10 ..'K' end;return tostring(v) end
local function clock(s) s=math.ceil(s);return string.format('%d:%02d',math.floor(s/60),s-math.floor(s/60)*60) end
local ACT={fold='PK_fold',check='PK_check',call='PK_callw',bet='PK_betw',raise='PK_raisew',allin='PK_allin',sb='PK_sb',bb='PK_bb'}
local ACTFB={fold='FOLD',check='CHECK',call='CALL',bet='BET',raise='RAISE',allin='ALL IN',sb='SMALL BLIND',bb='BIG BLIND'}
local STREET={pre='PK_street_pre',flop='PK_street_flop',turn='PK_street_turn',river='PK_street_river',show='PK_street_show'}
local STREETFB={pre='PRE-FLOP',flop='FLOP',turn='TURN',river='RIVER',show='SHOWDOWN'}
local function catName(c) c=tonumber(c) or 0;return T(D.CAT[c] or '',D.CAT_FB[c] or '') end
----------------------------------------------------------------------------
-- the rooms
----------------------------------------------------------------------------
Q.showPw=false
local function masked(f,on) if f and f.prpgeMasked~=on then if f.setMasked then pcall(f.setMasked,f,on) end;f.prpgeMasked=on end end
local function pwField(ui,f,r,mx,my)
 local kw=math.min(110,math.floor(r.w*.28))
 masked(f,not Q.showPw);U.place(f,ui,{x=r.x,y=r.y,w=r.w-kw-8,h=r.h})
 goldKey(ui,{x=r.x+r.w-kw,y=r.y,w=kw,h=r.h},Q.showPw and T('CZ_rl_hide','HIDE') or T('CZ_rl_show','SHOW'),function() Q.showPw=not Q.showPw;sound('Key') end,Q.showPw,false,mx,my)
end
local function askList(force) if force or now()-Q.listAt>3 then Q.listAt=now();ask('List',{}) end end
local function stepper(ui,r,label,lo,hi,step,value,fn,mx,my)
 local bw=r.h
 goldKey(ui,{x=r.x,y=r.y,w=bw,h=r.h},'-',function() fn(math.max(lo,value-step));sound('Key') end,false,value<=lo,mx,my)
 Skin.Rounded(ui,r.x+bw+6,r.y,r.w-2*bw-12,r.h,6,P.well,1);centre(ui,label,r.x+r.w/2,r.y+(r.h-lh(UIFont.Medium))/2,r.w-2*bw-16,P.text,UIFont.Medium)
 goldKey(ui,{x=r.x+r.w-bw,y=r.y,w=bw,h=r.h},'+',function() fn(math.min(hi,value+step));sound('Key') end,false,value>=hi,mx,my)
end
-- the buy-in: from the table's minimum to its maximum, never more than the bank balance
local function buyRange()
 local c=Q.cfg or {};local p=pc()
 local lo=tonumber(c.minBuy or p.minBuy) or 400;local hi=tonumber(c.maxBuy or p.maxBuy) or 4000
 local bal=math.floor(tonumber(B.state and B.state.bal) or 0)
 return lo,math.max(lo,math.min(hi,bal)),tonumber(c.bb or p.bb) or 20
end
function CZ.PokerBuy() local lo,hi,bb=buyRange();Q.buy=clamp(Q.buy or math.min(hi,lo*2),lo,hi);return Q.buy,lo,hi,bb end
function CZ.PokerRooms(ui,inner,mx,my,t)
 askList(false)
 local gap=16;local lw=math.floor(inner.w*.58);local rw=inner.w-lw-gap
 local L={x=inner.x,y=inner.y,w=lw,h=inner.h}
 Skin.Rounded(ui,L.x,L.y,L.w,L.h,10,{.02,.08,.04},1);ui:drawRectBorder(L.x,L.y,L.w,L.h,.7,gold[1],gold[2],gold[3])
 line(ui,T('CZ_rl_rooms','ROOMS'),L.x+14,L.y+10,L.w*.5,gold,UIFont.Medium)
 goldKey(ui,{x=L.x+L.w-130,y=L.y+8,w=118,h=lh()+10},T('CZ_rl_refresh','REFRESH'),function() askList(true);sound('Key') end,false,false,mx,my)
 goldKey(ui,{x=L.x+L.w-256,y=L.y+8,w=118,h=lh()+10},T('PK_rules','RULES'),function() Q.rules=true;sound('Key') end,false,false,mx,my)
 local y=L.y+lh(UIFont.Medium)+24;local rh=lh()*2+20
 local list=Q.list or {}
 local buy=CZ.PokerBuy()
 if #list==0 then centre(ui,Q.list and T('CZ_rl_none','No room yet: create the first one') or T('CZ_rl_loading','Asking the server...'),L.x+L.w/2,y+20,L.w-30,P.muted) end
 for _,rm in ipairs(list) do
  if y+rh>L.y+L.h-8 then break end
  local r={x=L.x+12,y=y,w=L.w-24,h=rh};local sel=Q.pick==rm.id;local hov=inside(mx,my,r)
  Skin.Rounded(ui,r.x,r.y,r.w,r.h,8,sel and {.08,.30,.14} or hov and {.06,.22,.10} or {.04,.14,.07},1)
  ui:drawRectBorder(r.x,r.y,r.w,r.h,sel and 1 or .45,gold[1],gold[2],gold[3])
  local full=(tonumber(rm.n) or 0)>=(tonumber(rm.max) or 0)
  local ix=r.x+12;if rm.lock and U.glyph then U.glyph(ui,'Lock',ix,r.y+8,lh(UIFont.Medium),amber,1);ix=ix+lh(UIFont.Medium)+6 end
  line(ui,tostring(rm.name),ix,r.y+8,r.w*.62-(ix-r.x-12),gold,UIFont.Medium)
  line(ui,sub(T('CZ_rl_host','Host: [NAME]'),'NAME',tostring(rm.owner or '')),r.x+12,r.y+lh(UIFont.Medium)+12,r.w*.62,P.muted)
  line(ui,sub(sub(T('CZ_rl_seats','[N] / [M] seats'),'N',rm.n or 0),'M',rm.max or 0),r.x+r.w*.66,r.y+8,r.w*.32,full and red or green)
  line(ui,rm.lock and T('CZ_rl_locked','Password') or T('CZ_rl_open','Open'),r.x+r.w*.66,r.y+lh(UIFont.Medium)+12,r.w*.32,rm.lock and amber or P.muted)
  if not full then hit(ui,r,function()
   if rm.lock then Q.pick=rm.id;sound('Key') else Q.ask=now();ask('Join',{id=rm.id,buy=buy}) end end) end
  y=y+rh+8
 end
 local R={x=L.x+L.w+gap,y=inner.y,w=rw,h=inner.h}
 Skin.Rounded(ui,R.x,R.y,R.w,R.h,10,{.02,.08,.04},1);ui:drawRectBorder(R.x,R.y,R.w,R.h,.7,gold[1],gold[2],gold[3])
 local x0,w0=R.x+16,R.w-32;local yy=R.y+10;local fh=lh(UIFont.Medium)+12
 -- the buy-in (for a room created or joined)
 local b,lo,hi,bb=CZ.PokerBuy()
 line(ui,T('PK_buyin','Buy-in'),x0,yy,w0*.5,P.muted);line(ui,sub(sub(T('PK_blinds','Blinds [SB] / [BB]'),'SB',money(math.max(1,math.floor(bb/2)))),'BB',money(bb)),x0+w0*.5,yy,w0*.5,P.muted);yy=yy+lh()+4
 stepper(ui,{x=x0,y=yy,w=w0,h=fh},money(b),lo,hi,math.max(bb*5,math.floor((hi-lo)/10)),b,function(n) Q.buy=n end,mx,my);yy=yy+fh+6
 line(ui,sub(sub(T('PK_buyrange','Buy-in [MIN] to [MAX] from the bank'),'MIN',money(lo)),'MAX',money(tonumber((Q.cfg or {}).maxBuy or pc().maxBuy) or hi)),x0,yy,w0,P.muted);yy=yy+lh()+12
 if Q.pick then
  local rm;for _,o in ipairs(list) do if o.id==Q.pick then rm=o end end
  if not rm then Q.pick=nil else
   line(ui,T('CZ_rl_join','JOIN A ROOM'),x0,yy,w0,gold,UIFont.Medium);yy=yy+lh(UIFont.Medium)+8
   line(ui,tostring(rm.name),x0,yy,w0,P.text,UIFont.Medium);yy=yy+lh(UIFont.Medium)+10
   line(ui,T('CZ_rl_pw','Password'),x0,yy,w0,P.muted);yy=yy+lh()+4
   local f=U.field('pkJoinPw',16);pwField(ui,f,{x=x0,y=yy,w=w0,h=fh},mx,my);yy=yy+fh+12
   local kw=math.floor((w0-10)/2)
   goldKey(ui,{x=x0,y=yy,w=kw,h=fh},T('CZ_rl_joinkey','JOIN'),function() Q.ask=now();ask('Join',{id=rm.id,pw=U.fieldText(f),buy=b}) end,false,Q.ask~=nil,mx,my)
   goldKey(ui,{x=x0+kw+10,y=yy,w=w0-kw-10,h=fh},T('CZ_b_close','CLOSE'),function() Q.pick=nil;sound('Key') end,false,false,mx,my)
   return
  end
 end
 line(ui,T('CZ_rl_create','CREATE A ROOM'),x0,yy,w0,gold,UIFont.Medium);yy=yy+lh(UIFont.Medium)+8
 line(ui,T('CZ_rl_name','Room name'),x0,yy,w0,P.muted);yy=yy+lh()+4
 local fn=U.field('pkName',24);U.place(fn,ui,{x=x0,y=yy,w=w0,h=fh});yy=yy+fh+8
 line(ui,T('CZ_rl_pwopt','Password (empty = open to all)'),x0,yy,w0,P.muted);yy=yy+lh()+4
 local fp=U.field('pkPw',16);pwField(ui,fp,{x=x0,y=yy,w=w0,h=fh},mx,my);yy=yy+fh+8
 local mp=tonumber((Q.cfg or {}).maxp or pc().maxp) or 6
 Q.maxp=clamp(Q.maxp or mp,2,mp)
 line(ui,T('CZ_rl_maxp','Seats'),x0,yy,w0,P.muted);yy=yy+lh()+4
 stepper(ui,{x=x0,y=yy,w=math.min(w0,240),h=fh},tostring(Q.maxp),2,mp,1,Q.maxp,function(n) Q.maxp=n end,mx,my);yy=yy+fh+12
 local kh=math.max(lh(UIFont.Large)+lh()+14,fh*2)
 CZ.BigKey(ui,{x=x0,y=yy,w=w0,h=kh},T('CZ_rl_createkey','CREATE'),sub(T('PK_sitwith','Sit down with [A]'),'A',money(b)),Q.ask==nil,Q.ask~=nil,
  function() Q.ask=now();sound('Key');ask('Create',{name=U.fieldText(fn),pw=U.fieldText(fp),max=Q.maxp,buy=b}) end,mx,my,t)
 yy=yy+kh+10
end
----------------------------------------------------------------------------
-- the rules
----------------------------------------------------------------------------
local RULES={'PK_rule1','PK_rule2','PK_rule3','PK_rule4','PK_rule5','PK_rule6','PK_rule7','PK_rule8'}
function CZ.PokerRules(ui,r,mx,my)
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,10,{.02,.08,.04},1);ui:drawRectBorder(r.x,r.y,r.w,r.h,.8,gold[1],gold[2],gold[3])
 local y=r.y+12;line(ui,T('PK_rules','RULES'),r.x+16,y,r.w-32,gold,UIFont.Medium);y=y+lh(UIFont.Medium)+10
 for i,k in ipairs(RULES) do
  for j,s in ipairs(U.wrap and U.wrap(T(k,k),r.w-60) or {T(k,k)}) do
   if y+lh()>r.y+r.h-lh(UIFont.Medium)-30 then break end
   if j==1 then centre(ui,tostring(i),r.x+26,y,20,gold) end
   line(ui,s,r.x+44,y,r.w-60,P.text);y=y+lh()+2
  end
  y=y+6
 end
 goldKey(ui,{x=r.x+16,y=r.y+r.h-lh(UIFont.Medium)-24,w=math.min(320,r.w-32),h=lh(UIFont.Medium)+14},T('PK_back','BACK'),function() Q.rules=false;sound('Key') end,false,false,mx,my)
end
----------------------------------------------------------------------------
-- the table
----------------------------------------------------------------------------
-- seat places around the oval, the survivor of this game at the bottom
local function seatXY(v,pos,cx,cy,rx,ry)
 local s=mySeat(v);local mine=s and s.pos or 1;local n=math.max(2,tonumber(v.max) or 6)
 local k=(pos-mine);k=k-math.floor(k/n)*n
 local a=math.pi/2+k/n*math.pi*2
 return cx+math.cos(a)*rx,cy+math.sin(a)*ry,a
end
local function cardW(h) return math.floor(h*.70) end
function CZ.PokerSeat(ui,v,s,x,y,sw,sh,mx,my,t)
 local u=me();local isMe=s.u==u;local turn=v.cur==s.u and v.phase=='play'
 local res=v.result;local won=s.won and s.won>0 and res
 local frame={x=x-sw/2,y=y-sh/2,w=sw,h=sh}
 local bg=s.folded and {.06,.06,.06} or {.04,.12,.07}
 Skin.Rounded(ui,frame.x,frame.y,frame.w,frame.h,10,bg,.92)
 local bc=(won and green) or (turn and gold) or (isMe and amber) or {.4,.5,.4}
 ui:drawRectBorder(frame.x,frame.y,frame.w,frame.h,(turn or won) and 1 or .55,bc[1],bc[2],bc[3])
 -- the face
 local fs=math.floor(sh-12);local face={x=frame.x+6,y=frame.y+6,w=fs,h=fs}
 Skin.Rounded(ui,face.x,face.y,face.w,face.h,8,{.02,.04,.03},1)
 local drawn=Faces and Faces.Place('pk:'..tostring(s.u),ui,face.x+1,face.y+1,face.w-2,face.h-2,{u=s.u,look=s.look,on=not s.gone},T('PK_away','away'),FACE)
 if not drawn then centre(ui,tostring(s.n or '?'):sub(1,1),face.x+face.w/2,face.y+(face.h-lh(UIFont.Large))/2,face.w,gold,UIFont.Large) end
 -- the name, chips, the last move
 local tx=face.x+face.w+8;local tw=frame.x+frame.w-tx-6
 line(ui,tostring(s.n or s.u),tx,frame.y+6,tw,isMe and gold or P.text)
 line(ui,money(s.stack or 0),tx,frame.y+8+lh(),tw,(s.stack or 0)>0 and {.95,.92,.82} or red,UIFont.Medium)
 local tag,tc=nil,P.muted
 if s.gone then tag=T('PK_away','away');tc=red
 elseif won then tag='+'..money(s.won);tc=green
 elseif s.allin then tag=T('PK_allin','ALL IN');tc=amber
 elseif s.last then tag=T(ACT[s.last] or '',ACTFB[s.last] or tostring(s.last));tc=(s.last=='fold') and {.6,.5,.5} or gold end
 if res and res.show and s.cat and not s.folded then tag=catName(s.cat);tc=won and green or P.text end
 if tag then line(ui,tag,tx,frame.y+10+lh()+lh(UIFont.Medium),tw,tc) end
 -- the clock of the one whose turn it is
 if turn then local k=clamp(left(v.turnEnds)/((tonumber(v.turn) or 30000)/1000),0,1)
  ui:drawRect(frame.x+4,frame.y+frame.h-5,(frame.w-8)*k,3,1,k<.25 and 1 or gold[1],k<.25 and .3 or gold[2],k<.25 and .25 or gold[3]) end
 return frame
end
function CZ.PokerStatus(v)
 if v.phase=='wait' then return v.startAt and sub(T('PK_starting','Next hand in [T]'),'T',clock(left(v.startAt))) or T('PK_wait','Waiting for players (at least 2 with chips)') end
 if v.result then
  local p1=v.result.pots and v.result.pots[1];if not p1 then return '' end
  local names={};for _,w in ipairs(p1.win or {}) do for _,s in ipairs(v.seats) do if s.u==w then names[#names+1]=tostring(s.n) end end end
  local total=0;for _,p in ipairs(v.result.pots or {}) do total=total+(tonumber(p.amt) or 0) end
  local txt=sub(sub(T('PK_wins','[NAME] wins [A]'),'NAME',table.concat(names,' & ')),'A',money(#(v.result.pots or {})>1 and total or (p1.amt or 0)))
  if (p1.cat or 0)>0 then txt=txt..'  -  '..catName(p1.cat) end
  if #(p1.win or {})>1 then txt=T('PK_split','Split pot')..': '..txt end
  return txt
 end
 return T(STREET[v.street] or '',STREETFB[v.street] or '')
end
function CZ.PokerTable(ui,inner,mx,my,t)
 local v=Q.view;local u=me()
 local barH=math.max(lh(UIFont.Medium)*3+lh()+36,math.floor(inner.h*.24))
 local area={x=inner.x,y=inner.y,w=inner.w,h=inner.h-barH-8}
 local cx,cy=area.x+area.w/2,area.y+area.h/2
 local rx,ry=area.w*.36,area.h*.30
 -- the felt and its rail
 oval(ui,cx,cy+4,rx+26,ry+26,{0,0,0},.35);oval(ui,cx,cy,rx+22,ry+22,{.30,.17,.06},1);oval(ui,cx,cy,rx+14,ry+14,{.50,.32,.10},1);oval(ui,cx,cy,rx,ry,{.04,.32,.16},1)
 oval(ui,cx,cy,rx*.80,ry*.78,{.05,.36,.18},1)
 -- the board, the pot, the street
 local ch=math.floor(math.min(ry*.62,rx*.22));local cw=cardW(ch);local gap=8
 local bx=cx-(5*cw+4*gap)/2;local by=cy-ch/2-lh()
 for i=1,5 do local c=v.board and v.board[i];local x=bx+(i-1)*(cw+gap)
  if c then CZ.Card(ui,x,by,cw,ch,c,true) else Skin.Rounded(ui,x,by,cw,ch,6,{.03,.24,.12},1);ui:drawRectBorder(x,by,cw,ch,.35,.9,.85,.6) end end
 local txt=CZ.PokerStatus(v)
 local py=by+ch+8
 if v.pot and v.pot>0 and not v.result then centre(ui,sub(T('PK_pot','POT [A]'),'A',money(v.pot)),cx,py,rx,{.95,.92,.82},UIFont.Medium);py=py+lh(UIFont.Medium)+2 end
 centre(ui,txt or '',cx,py,rx*1.6,v.result and green or gold,UIFont.Medium)
 -- the seats
 local sw=math.floor(math.min(area.w*.20,260));local sh=math.floor(math.max(lh()*2+lh(UIFont.Medium)+22,math.min(area.h*.20,110)))
 for _,s in ipairs(v.seats or {}) do
  local x,y,a=seatXY(v,s.pos,cx,cy,rx+sw*.38,ry+sh*.62)
  x=clamp(x,area.x+sw/2+2,area.x+area.w-sw/2-2);y=clamp(y,area.y+sh/2+2,area.y+area.h-sh/2-2)
  local fr=CZ.PokerSeat(ui,v,s,x,y,sw,sh,mx,my,t)
  -- cards and the bet just outside the seat, toward the middle (above / below a seat at the top / bottom, beside one at
  -- the side), the dealer button at its corner
  local kh=math.floor(sh*.62);local kw=cardW(kh)
  local dx,dy=cx-x,cy-y;local vert=math.abs(dy)*sw>math.abs(dx)*sh*1.4
  local ix,iy,bx2,by2
  if vert then local sg=dy>0 and 1 or -1;ix=x+sw/2+kw+14;iy=y;bx2=x;by2=y+sg*(sh/2+16)   -- (beside: the board stays clear)
  else local sg=dx>0 and 1 or -1;ix=x+sg*(sw/2+kw+10);iy=y;bx2=ix;by2=y+sg*0+kh/2+16 end
  if s.inHand and not s.folded and s.u~=u then
   for i=1,2 do local c=s.cards and s.cards[i];CZ.Card(ui,ix-kw-2+(i-1)*(kw+4),iy-kh/2,kw,kh,c or 0,c~=nil) end
  end
  if (s.bet or 0)>0 then
   if s.u==u then bx2,by2=x-sw/2-40,y-sh/2+12 end
   disk(ui,bx2,by2,11,{.85,.15,.15},1);disk(ui,bx2,by2,7,{.96,.94,.88},1);line(ui,money(s.bet),bx2+15,by2-lh()/2,140,{.95,.92,.82}) end
  if v.dealerU==s.u then local dx,dy=cx+(x-cx)*.78+sw*.30,cy+(y-cy)*.78
   disk(ui,dx,dy,12,{.96,.96,.96},1);centre(ui,'D',dx,dy-lh()/2,20,{.1,.1,.1}) end
 end
 return {x=area.x,y=area.y+area.h+8,w=area.w,h=barH}
end
-- your turn: the keys (only what the rules allow)
function CZ.PokerBar(ui,r,mx,my,t)
 local v=Q.view;local s=mySeat(v);local u=me()
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,10,{.02,.08,.04},1);ui:drawRectBorder(r.x,r.y,r.w,r.h,.6,gold[1],gold[2],gold[3])
 local kh=math.floor((r.h-24)/2);local y1,y2=r.y+8,r.y+16+kh
 -- right: LEAVE, TOP UP, RULES
 local sw=math.floor(r.w*.22);local sx=r.x+r.w-sw-10
 goldKey(ui,{x=sx,y=y1,w=sw,h=kh},T('CZ_rl_leave','LEAVE'),function() ask('Leave',{});Q.view=nil;Q.listAt=-100;hideFaces() end,false,false,mx,my)
 local inHand=v.phase~='wait' and v.phase~='result' and s and s.inHand and not s.folded
 local mx2=tonumber(v.maxBuy) or 0;local room=mx2-(s and s.stack or 0)
 local hw=math.floor((sw-8)/2)
 goldKey(ui,{x=sx,y=y2,w=hw,h=kh},T('PK_topup','TOP UP'),function() ask('TopUp',{amt=room}) end,false,inHand or room<=0,mx,my)
 goldKey(ui,{x=sx+hw+8,y=y2,w=sw-hw-8,h=kh},T('PK_rules','RULES'),function() Q.rules=not Q.rules;sound('Key') end,Q.rules,false,mx,my)
 local aw=sx-r.x-20;local ax=r.x+10
 -- my two cards, big, at the left of the bar
 local kh0=r.h-16;local kw0=cardW(kh0)
 if s and s.inHand and not s.folded then for i=1,2 do local c=s.cards and s.cards[i];CZ.Card(ui,ax+(i-1)*(kw0+6),r.y+8,kw0,kh0,c or 0,c~=nil) end
  ax=ax+kw0*2+20;aw=aw-kw0*2-10 end
 if v.cur~=u or v.phase~='play' then
  local msg
  local col=P.text
  if v.result then msg=CZ.PokerStatus(v);col=green
  elseif s and (s.stack or 0)<=0 and not inHand then msg=T('PK_out','Out of chips: TOP UP to play')
  elseif v.phase=='play' and v.cur then local nm='?';for _,o in ipairs(v.seats) do if o.u==v.cur then nm=tostring(o.n) end end
   msg=sub(sub(T('PK_turnof','[NAME] is thinking  [T]'),'NAME',nm),'T',clock(left(v.turnEnds)))
  else msg=sub(sub(T('PK_blinds','Blinds [SB] / [BB]'),'SB',money(v.sb or 0)),'BB',money(v.bb or 0)) end
  centre(ui,msg,ax+aw/2,r.y+(r.h-lh(UIFont.Medium))/2,aw,col,UIFont.Medium)
  return
 end
 -- my turn
 local toCall=tonumber(v.toCall) or 0;local stack=tonumber(s and s.stack) or 0;local bet=tonumber(s and s.bet) or 0
 local most=bet+stack;local minTo=math.min(most,tonumber(v.minTo) or (tonumber(v.curBet) or 0)+(tonumber(v.bb) or 20))
 Q.raise=clamp(Q.raise or minTo,minTo,most)
 local n=3;local kw=math.floor((aw-16)/n)
 centre(ui,sub(T('PK_yourturn','YOUR TURN  [T]'),'T',clock(left(v.turnEnds))),ax+aw/2,y1-2,aw,gold)
 local ky=y1+lh()+2;local kh1=kh-lh()+2
 goldKey(ui,{x=ax,y=ky,w=kw,h=kh1},T('PK_fold','FOLD'),function() ask('Act',{a='fold'}) end,false,false,mx,my,{1,.5,.45})
 if toCall<=0 then goldKey(ui,{x=ax+kw+8,y=ky,w=kw,h=kh1},T('PK_check','CHECK'),function() ask('Act',{a='check'}) end,false,false,mx,my)
 else goldKey(ui,{x=ax+kw+8,y=ky,w=kw,h=kh1},sub(T('PK_call','CALL [A]'),'A',money(math.min(toCall,stack))),function() ask('Act',{a='call'}) end,false,false,mx,my) end
 local canRaise=v.canRaise and most>(tonumber(v.curBet) or 0)
 local label=(tonumber(v.curBet) or 0)>0 and T('PK_raise','RAISE TO [A]') or T('PK_bet','BET [A]')
 local isAll=Q.raise>=most
 goldKey(ui,{x=ax+2*(kw+8),y=ky,w=aw-2*(kw+8),h=kh1},isAll and T('PK_allin','ALL IN') or sub(label,'A',money(Q.raise)),function()
  if Q.raise>=most then ask('Act',{a='allin'}) else ask('Act',{a='raise',to=Q.raise}) end end,false,not canRaise and stack<=toCall,mx,my,isAll and amber or gold)
 if not canRaise and stack>toCall then return end
 -- the amount: - / + (a big blind), MIN, 1/2 POT, POT, ALL IN
 local bb=tonumber(v.bb) or 20;local pot=(tonumber(v.pot) or 0)+toCall
 local pw=math.floor((aw-40)/6)
 local opts={{'-',function() Q.raise=math.max(minTo,Q.raise-bb) end},{'+',function() Q.raise=math.min(most,Q.raise+bb) end},
  {T('PK_min','MIN'),function() Q.raise=minTo end},{T('PK_half','1/2 POT'),function() Q.raise=clamp((tonumber(v.curBet) or 0)+math.floor(pot/2),minTo,most) end},
  {T('PK_potkey','POT'),function() Q.raise=clamp((tonumber(v.curBet) or 0)+pot,minTo,most) end},{T('PK_allin','ALL IN'),function() Q.raise=most end}}
 for i,o in ipairs(opts) do goldKey(ui,{x=ax+(i-1)*(pw+8),y=y2,w=pw,h=kh},o[1],function() o[2]();sound('Key') end,false,false,mx,my) end
end
function CZ.PokerRoom(ui,inner,mx,my,t)
 if now()-(Q.seen or 0)>8 then askList(false) end
 if Q.rules then hideFaces();return CZ.PokerRules(ui,inner,mx,my) end
 local bar=CZ.PokerTable(ui,inner,mx,my,t)
 CZ.PokerBar(ui,bar,mx,my,t)
end
function CZ.Poker(ui,area,mx,my,t)
 local v=Q.view
 local title=v and tostring(v.name) or T('CZ_poker','POKER NIGHT')
 local inner=CZ.Cabinet(ui,area,title,t,function(jr)
  Skin.Rounded(ui,jr.x,jr.y,jr.w,jr.h,6,{.02,0,0},1);ui:drawRectBorder(jr.x,jr.y,jr.w,jr.h,.8,1,.3,.25)
  centre(ui,T('BankJackpot','JACKPOT')..'  '..money(B.Jackpot()),jr.x+jr.w/2,jr.y+(jr.h-lh(UIFont.Medium))/2,jr.w-14,{1,.40,.30},UIFont.Medium)
 end)
 if v then return CZ.PokerRoom(ui,inner,mx,my,t) end
 if Q.rules then hideFaces();return CZ.PokerRules(ui,inner,mx,my) end
 hideFaces()
 return CZ.PokerRooms(ui,inner,mx,my,t)
end
PRPGE_PDAPoker=Q
return Q
