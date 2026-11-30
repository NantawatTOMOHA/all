-- Survivor PDA 1.0.12 (user): LUCKY DICE of the LUCKY SURVIVOR casino (Bank > CASINO > LUCKY ONLINE > LUCKY DICE):
-- LIAR'S DICE between the survivors of a room. The server decides everything (server/PRPGE_BankDice.lua, module
-- PRPGEDice); this page shows:
--   * the ROOMS (like the roulette and the poker: JOIN, a password for a locked room, CREATE with a name, a password,
--     the seats and the STAKE every survivor puts in the pot of a game);
--   * the TABLE: every survivor with their 3D face (PRPGE_ContactPortrait), the dice left in their cup, their last bid,
--     the clock of whoever's turn it is; in the middle the bid to beat, the dice on the table and the pot; when the cups
--     are lifted everyone's dice, the ones that count lit, and who loses a die; the winner of the pot;
--   * YOUR TURN: your dice, the number of dice (- / +) and the face (2..6) of your bid, BID and LIAR!; LEAVE and RULES.
if isServer and isServer() and not (isClient and isClient()) then return {} end
local CZ=PRPGE_PDACasino;if type(CZ)~='table' then return {} end
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local TC=require 'PRPGE_TradersClient'
local B=require 'PRPGE_PDABank'
local D=require 'PRPGE_DiceData'
local okF,Faces=pcall(require,'PRPGE_ContactPortrait');if not okF or type(Faces)~='table' then Faces=nil end
-- (user) the face only, framed like the player HUD card's portrait (PRPGE_PlayerCard: zoom 21, y offset -0.88)
local FACE={zoom=21,yOffset=-0.88}
-- (user: a face stayed a moment after leaving the room) the faces of this table hidden at once when it is not drawn
local function hideFaces()
 if not Faces or type(Faces.pool)~='table' then return end
 local okP,Pt=pcall(require,'PRPGE_Portrait');if not okP or type(Pt)~='table' or not Pt.Hide then return end
 for s,e in pairs(Faces.pool) do if type(s)=='string' and s:sub(1,3)=='dc:' and e.m then pcall(Pt.Hide,e.m) end end
end
CZ.DiceHideFaces=hideFaces
local U=B.U;local P=PDA.P
local gold,red,green,amber=U.gold,U.red,U.green,U.amber
local line,centre,hit,inside,lh,money,clamp,now,sound=U.line,U.centre,U.hit,U.inside,U.lh,U.money,U.clamp,U.now,U.sound
local function T(k,fb) return TC.T and TC.T(k,fb) or fb end
local function sub(s,k,v) local i,j=string.find(s,'['..k..']',1,true);if i then return s:sub(1,i-1)..tostring(v)..s:sub(j+1) end;return s end
local function cas() return B.state and type(B.state.casino)=='table' and B.state.casino or {} end
local function dcfg() return cas().dice or {} end
local MODULE='PRPGEDice'
local Q={list=nil,listAt=-100,view=nil,off=0,ask=nil,maxp=nil,pick=nil,stake=nil,q=nil,f=nil,rules=false,seen=0}
CZ.dice=Q
local function ms() local ok,v=pcall(getTimestampMs);return ok and tonumber(v) or 0 end
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function me() local p=U.player and U.player();local ok,u=pcall(function() return p:getUsername() end);return ok and u and tostring(u) or '' end
function CZ.DiceAsk(cmd,args)
 local p=U.player and U.player();if not p then return false end
 args=args or {}
 if single() then return PRPGE_SP_Dice and PRPGE_SP_Dice(p,cmd,args) or false end
 if sendClientCommand then sendClientCommand(p,MODULE,cmd,args);return true end
 return false
end
local ask=CZ.DiceAsk
local function status(code) B.Status(T(tostring(code),tostring(code)),false);sound('Deny') end
local function mySeat(v) v=v or Q.view;local u=me();for _,s in ipairs(v and v.seats or {}) do if s.u==u then return s end end end
local function nameOf(v,u) for _,s in ipairs(v and v.seats or {}) do if s.u==u then return tostring(s.n) end end;return tostring(u or '?') end
Q.HANDLERS={
 Rooms=function(a) Q.list=type(a.rooms)=='table' and a.rooms or {};Q.cfg=a;if not a.room and Q.view then Q.view=nil end end,
 Room=function(a)
  local old=Q.view;Q.view=a;Q.off=(tonumber(a.now) or ms())-ms();Q.seen=now()
  if a.phase=='play' and (not old or old.phase~='play' or old.round~=a.round or old.gameNo~=a.gameNo) then sound('Drop');Q.q=nil;Q.f=nil end   -- the dice rolled
  if a.reveal and not (old and old.reveal) then sound('SlotSpin') end
  if a.cur==me() and (not old or old.cur~=me()) then sound('Hover') end
  if a.bid and old and old.bid and (old.bid.q~=a.bid.q or old.bid.f~=a.bid.f) and a.bid.u~=me() then sound('RLChipOn') end
  if a.result and not (old and old.result) then if a.result.winner==me() then sound('SlotWin');B.burst(nil,nil,40,'Coin') else sound('Deny') end end
 end,
 Result=function(a)
  Q.ask=nil;local info=type(a.info)=='table' and a.info or {}
  if not a.ok then status(a.code);return end
  if info.bal and B.state then B.state.bal=info.bal end
  if a.op=='Leave' then Q.view=nil;Q.listAt=-100;Q.rules=false;hideFaces()
  elseif a.op=='Create' or a.op=='Join' then sound('TradeBuy');Q.pick=nil
  elseif a.op=='Bid' then sound('RLChipOn') elseif a.op=='Liar' then sound('Key') end
 end,
}
function Q.OnServer(module,command,args)
 if module~=MODULE then return end
 local h=Q.HANDLERS[command];if h then local ok,err=pcall(h,type(args)=='table' and args or {});if not ok then print('[PRPGE Dice] '..tostring(command)..': '..tostring(err)) end end
end
if Events and Events.OnServerCommand then Events.OnServerCommand.Add(Q.OnServer) end
local function left(at) if not at then return 0 end;return math.max(0,((tonumber(at) or 0)-(ms()+Q.off))/1000) end
local function clock(s) s=math.ceil(s);return string.format('%d:%02d',math.floor(s/60),s-math.floor(s/60)*60) end
----------------------------------------------------------------------------
-- pieces: keys, a die, the oval
----------------------------------------------------------------------------
local function goldKey(ui,r,label,fn,on,disabled,mx,my,c)
 c=c or gold;local hov=inside(mx,my,r) and not disabled
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,8,disabled and {.08,.06,.06} or (on and {.36,.16,.06}) or hov and {.30,.12,.06} or {.16,.07,.04},1)
 ui:drawRectBorder(r.x,r.y,r.w,r.h,disabled and .25 or (on or hov) and 1 or .6,c[1],c[2],c[3])
 centre(ui,label,r.x+r.w/2,r.y+(r.h-lh(UIFont.Medium))/2,r.w-10,disabled and {.42,.38,.34} or c,UIFont.Medium)
 if not disabled then hit(ui,r,fn) end
end
local circle
local function disk(ui,x,y,r,c,a)
 if circle==nil then circle=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_Circle.png') or false end
 if circle then ui:drawTextureScaled(circle,x-r,y-r,r*2,r*2,a or 1,c[1],c[2],c[3]) else Skin.Rounded(ui,x-r,y-r,r*2,r*2,r,c,a or 1) end
end
local PIPS={[1]={{.5,.5}},[2]={{.27,.27},{.73,.73}},[3]={{.27,.27},{.5,.5},{.73,.73}},[4]={{.27,.27},{.73,.27},{.27,.73},{.73,.73}},
 [5]={{.27,.27},{.73,.27},{.5,.5},{.27,.73},{.73,.73}},[6]={{.27,.25},{.73,.25},{.27,.5},{.73,.5},{.27,.75},{.73,.75}}}
-- a die: face 1..6 (0 = hidden, a dark die), lit = it counts for the bid
function CZ.Die(ui,x,y,s,face,lit,dim)
 local body=face==0 and {.42,.24,.12} or (lit and {1,.92,.55} or {.96,.94,.90})   -- (a hidden die: a dark wooden one)
 Skin.Rounded(ui,x+2,y+3,s,s,math.max(3,s*.18),{0,0,0},.35)
 Skin.Rounded(ui,x,y,s,s,math.max(3,s*.18),body,dim and .45 or 1)
 ui:drawRectBorder(x,y,s,s,lit and 1 or .55,lit and 1 or .45,lit and .7 or .40,lit and .2 or .35)
 local pip=(face==1) and {.80,.10,.10} or {.12,.10,.10}
 for _,p in ipairs(PIPS[face] or {}) do disk(ui,x+p[1]*s,y+p[2]*s,math.max(1.5,s*.09),pip,dim and .5 or 1) end
end
local function oval(ui,cx,cy,rx,ry,c,a)
 local n=40;local TWO=math.pi*2
 for i=0,n-1 do local a1,a2=i/n*TWO,(i+1)/n*TWO
  ui:drawPolygon(nil,cx,cy,cx+math.cos(a1)*rx,cy+math.sin(a1)*ry,cx+math.cos(a2)*rx,cy+math.sin(a2)*ry,cx,cy,c[1],c[2],c[3],a or 1) end
end
local function bidText(b) if not b then return '' end;return sub(sub(T('DC_bidof','[Q] x [F]'),'Q',b.q),'F',b.f) end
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
local function stakeRange()
 local c=Q.cfg or {};local d=dcfg()
 local lo=tonumber(c.minStake or d.minStake) or 50;local hi=tonumber(c.maxStake or d.maxStake) or 5000
 local bal=math.floor(tonumber(B.state and B.state.bal) or 0)
 return lo,math.max(lo,math.min(hi,bal))
end
function CZ.DiceRooms(ui,inner,mx,my,t)
 askList(false)
 local gap=16;local lw=math.floor(inner.w*.58);local rw=inner.w-lw-gap
 local L={x=inner.x,y=inner.y,w=lw,h=inner.h}
 Skin.Rounded(ui,L.x,L.y,L.w,L.h,10,{.08,.04,.02},1);ui:drawRectBorder(L.x,L.y,L.w,L.h,.7,gold[1],gold[2],gold[3])
 line(ui,T('CZ_rl_rooms','ROOMS'),L.x+14,L.y+10,L.w*.4,gold,UIFont.Medium)
 goldKey(ui,{x=L.x+L.w-130,y=L.y+8,w=118,h=lh()+10},T('CZ_rl_refresh','REFRESH'),function() askList(true);sound('Key') end,false,false,mx,my)
 goldKey(ui,{x=L.x+L.w-256,y=L.y+8,w=118,h=lh()+10},T('PK_rules','RULES'),function() Q.rules=true;sound('Key') end,false,false,mx,my)
 local y=L.y+lh(UIFont.Medium)+24;local rh=lh()*2+20
 local list=Q.list or {}
 if #list==0 then centre(ui,Q.list and T('CZ_rl_none','No room yet: create the first one') or T('CZ_rl_loading','Asking the server...'),L.x+L.w/2,y+20,L.w-30,P.muted) end
 for _,rm in ipairs(list) do
  if y+rh>L.y+L.h-8 then break end
  local r={x=L.x+12,y=y,w=L.w-24,h=rh};local sel=Q.pick==rm.id;local hov=inside(mx,my,r)
  Skin.Rounded(ui,r.x,r.y,r.w,r.h,8,sel and {.30,.14,.06} or hov and {.22,.10,.05} or {.14,.06,.03},1)
  ui:drawRectBorder(r.x,r.y,r.w,r.h,sel and 1 or .45,gold[1],gold[2],gold[3])
  local full=(tonumber(rm.n) or 0)>=(tonumber(rm.max) or 0)
  local ix=r.x+12;if rm.lock and U.glyph then U.glyph(ui,'Lock',ix,r.y+8,lh(UIFont.Medium),amber,1);ix=ix+lh(UIFont.Medium)+6 end
  line(ui,tostring(rm.name),ix,r.y+8,r.w*.62-(ix-r.x-12),gold,UIFont.Medium)
  line(ui,sub(T('CZ_rl_host','Host: [NAME]'),'NAME',tostring(rm.owner or ''))..'   '..sub(T('DC_stake','Stake [A]'),'A',money(rm.stake or 0)),r.x+12,r.y+lh(UIFont.Medium)+12,r.w*.62,P.muted)
  line(ui,sub(sub(T('CZ_rl_seats','[N] / [M] seats'),'N',rm.n or 0),'M',rm.max or 0),r.x+r.w*.66,r.y+8,r.w*.32,full and red or green)
  line(ui,rm.lock and T('CZ_rl_locked','Password') or T('CZ_rl_open','Open'),r.x+r.w*.66,r.y+lh(UIFont.Medium)+12,r.w*.32,rm.lock and amber or P.muted)
  if not full then hit(ui,r,function() if rm.lock then Q.pick=rm.id;sound('Key') else Q.ask=now();ask('Join',{id=rm.id}) end end) end
  y=y+rh+8
 end
 local R={x=L.x+L.w+gap,y=inner.y,w=rw,h=inner.h}
 Skin.Rounded(ui,R.x,R.y,R.w,R.h,10,{.08,.04,.02},1);ui:drawRectBorder(R.x,R.y,R.w,R.h,.7,gold[1],gold[2],gold[3])
 local x0,w0=R.x+16,R.w-32;local yy=R.y+10;local fh=lh(UIFont.Medium)+12
 if Q.pick then
  local rm;for _,o in ipairs(list) do if o.id==Q.pick then rm=o end end
  if not rm then Q.pick=nil else
   line(ui,T('CZ_rl_join','JOIN A ROOM'),x0,yy,w0,gold,UIFont.Medium);yy=yy+lh(UIFont.Medium)+8
   line(ui,tostring(rm.name),x0,yy,w0,P.text,UIFont.Medium);yy=yy+lh(UIFont.Medium)+10
   line(ui,T('CZ_rl_pw','Password'),x0,yy,w0,P.muted);yy=yy+lh()+4
   local f=U.field('dcJoinPw',16);pwField(ui,f,{x=x0,y=yy,w=w0,h=fh},mx,my);yy=yy+fh+12
   local kw=math.floor((w0-10)/2)
   goldKey(ui,{x=x0,y=yy,w=kw,h=fh},T('CZ_rl_joinkey','JOIN'),function() Q.ask=now();ask('Join',{id=rm.id,pw=U.fieldText(f)}) end,false,Q.ask~=nil,mx,my)
   goldKey(ui,{x=x0+kw+10,y=yy,w=w0-kw-10,h=fh},T('CZ_b_close','CLOSE'),function() Q.pick=nil;sound('Key') end,false,false,mx,my)
   return
  end
 end
 line(ui,T('CZ_rl_create','CREATE A ROOM'),x0,yy,w0,gold,UIFont.Medium);yy=yy+lh(UIFont.Medium)+8
 line(ui,T('CZ_rl_name','Room name'),x0,yy,w0,P.muted);yy=yy+lh()+4
 local fn=U.field('dcName',24);U.place(fn,ui,{x=x0,y=yy,w=w0,h=fh});yy=yy+fh+8
 line(ui,T('CZ_rl_pwopt','Password (empty = open to all)'),x0,yy,w0,P.muted);yy=yy+lh()+4
 local fp=U.field('dcPw',16);pwField(ui,fp,{x=x0,y=yy,w=w0,h=fh},mx,my);yy=yy+fh+8
 local mp=tonumber((Q.cfg or {}).maxp or dcfg().maxp) or 6
 Q.maxp=clamp(Q.maxp or mp,2,mp)
 local lo,hi=stakeRange();Q.stake=clamp(Q.stake or lo*2,lo,hi)
 local half=math.floor((w0-10)/2)
 line(ui,T('CZ_rl_maxp','Seats'),x0,yy,half,P.muted);line(ui,T('DC_stakeask','Stake of a game'),x0+half+10,yy,half,P.muted);yy=yy+lh()+4
 stepper(ui,{x=x0,y=yy,w=half,h=fh},tostring(Q.maxp),2,mp,1,Q.maxp,function(n) Q.maxp=n end,mx,my)
 stepper(ui,{x=x0+half+10,y=yy,w=half,h=fh},money(Q.stake),lo,hi,math.max(10,math.floor(lo/2)),Q.stake,function(n) Q.stake=n end,mx,my);yy=yy+fh+12
 local kh=math.max(lh(UIFont.Large)+lh()+14,fh*2)
 CZ.BigKey(ui,{x=x0,y=yy,w=w0,h=kh},T('CZ_rl_createkey','CREATE'),sub(T('DC_potnote','Everyone puts [A] in the pot of a game'),'A',money(Q.stake)),Q.ask==nil,Q.ask~=nil,
  function() Q.ask=now();sound('Key');ask('Create',{name=U.fieldText(fn),pw=U.fieldText(fp),max=Q.maxp,stake=Q.stake}) end,mx,my,t)
end
----------------------------------------------------------------------------
-- the rules
----------------------------------------------------------------------------
local RULES={'DC_rule1','DC_rule2','DC_rule3','DC_rule4','DC_rule5','DC_rule6','DC_rule7'}
function CZ.DiceRules(ui,r,mx,my)
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,10,{.08,.04,.02},1);ui:drawRectBorder(r.x,r.y,r.w,r.h,.8,gold[1],gold[2],gold[3])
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
local function seatXY(v,pos,cx,cy,rx,ry)
 local s=mySeat(v);local mine=s and s.pos or 1;local n=math.max(2,tonumber(v.max) or 6)
 local k=(pos-mine);k=k-math.floor(k/n)*n
 local a=math.pi/2+k/n*math.pi*2
 return cx+math.cos(a)*rx,cy+math.sin(a)*ry
end
function CZ.DiceSeat(ui,v,s,x,y,sw,sh)
 local u=me();local isMe=s.u==u;local turn=v.cur==s.u and v.phase=='play'
 local won=v.result and v.result.winner==s.u
 local lost=v.reveal and v.reveal.loser==s.u
 local frame={x=x-sw/2,y=y-sh/2,w=sw,h=sh}
 Skin.Rounded(ui,frame.x,frame.y,frame.w,frame.h,10,s.out and {.06,.05,.05} or {.12,.07,.04},.92)
 local bc=(won and green) or (lost and red) or (turn and gold) or (isMe and amber) or {.5,.42,.35}
 ui:drawRectBorder(frame.x,frame.y,frame.w,frame.h,(turn or won or lost) and 1 or .55,bc[1],bc[2],bc[3])
 local fs=math.floor(sh-12);local face={x=frame.x+6,y=frame.y+6,w=fs,h=fs}
 Skin.Rounded(ui,face.x,face.y,face.w,face.h,8,{.04,.03,.02},1)
 local drawn=Faces and Faces.Place('dc:'..tostring(s.u),ui,face.x+1,face.y+1,face.w-2,face.h-2,{u=s.u,look=s.look,on=not s.gone},T('PK_away','away'),FACE)
 if not drawn then centre(ui,tostring(s.n or '?'):sub(1,1),face.x+face.w/2,face.y+(face.h-lh(UIFont.Large))/2,face.w,gold,UIFont.Large) end
 local tx=face.x+face.w+8;local tw=frame.x+frame.w-tx-6
 line(ui,tostring(s.n or s.u),tx,frame.y+6,tw,isMe and gold or P.text)
 -- the dice left in the cup (dark dice), or OUT
 local ds=math.floor(math.min(lh()+4,(tw-4*3)/5))
 if s.out then line(ui,T('DC_out','OUT'),tx,frame.y+8+lh(),tw,red,UIFont.Medium)
 elseif s.inGame then for i=1,(tonumber(s.nd) or 0) do CZ.Die(ui,tx+(i-1)*(ds+3),frame.y+10+lh(),ds,0) end
 else line(ui,T('DC_next','next game'),tx,frame.y+8+lh(),tw,P.muted) end
 local tag,tc=nil,P.muted
 if s.gone then tag=T('PK_away','away');tc=red
 elseif won then tag='+'..money(v.result.pot or 0);tc=green
 elseif s.last then tag=bidText(s.last);tc=gold end
 if tag then line(ui,tag,tx,frame.y+14+lh()+ds,tw,tc) end
 if turn then local k=clamp(left(v.turnEnds)/((tonumber(v.turn) or 20000)/1000),0,1)
  ui:drawRect(frame.x+4,frame.y+frame.h-5,(frame.w-8)*k,3,1,k<.25 and 1 or gold[1],k<.25 and .3 or gold[2],k<.25 and .25 or gold[3]) end
end
function CZ.DiceStatus(v)
 if v.phase=='wait' then return v.startAt and sub(T('DC_starting','Next game in [T]'),'T',clock(left(v.startAt))) or T('DC_wait','Waiting for players (at least 2 who can pay the stake)') end
 if v.result then return sub(sub(T('DC_wins','[NAME] wins the pot of [A]'),'NAME',tostring(v.result.name or '?')),'A',money(v.result.pot or 0)) end
 if v.reveal then local rv=v.reveal
  local s=sub(sub(T('DC_there','There were [N] x [F]'),'N',rv.count or 0),'F',rv.bid and rv.bid.f or 0)
  return s..'  -  '..sub(T('DC_loses','[NAME] loses a die'),'NAME',nameOf(v,rv.loser))
 end
 if v.bid then return sub(sub(T('DC_bidby','[NAME] bids [B]'),'NAME',nameOf(v,v.bid.u)),'B',bidText(v.bid)) end
 return T('DC_first','The first bid of the roll')
end
function CZ.DiceTable(ui,inner,mx,my,t)
 local v=Q.view
 local barH=math.max(lh(UIFont.Medium)*3+lh()+36,math.floor(inner.h*.24))
 local area={x=inner.x,y=inner.y,w=inner.w,h=inner.h-barH-8}
 local cx,cy=area.x+area.w/2,area.y+area.h/2
 local rx,ry=area.w*.36,area.h*.30
 oval(ui,cx,cy+4,rx+26,ry+26,{0,0,0},.35);oval(ui,cx,cy,rx+22,ry+22,{.30,.17,.06},1);oval(ui,cx,cy,rx+14,ry+14,{.50,.32,.10},1);oval(ui,cx,cy,rx,ry,{.32,.08,.06},1)
 oval(ui,cx,cy,rx*.80,ry*.78,{.38,.10,.07},1)
 -- the bid to beat, big: Q x a die
 local ds=math.floor(math.min(ry*.42,64))
 if v.bid then
  local qs=tostring(v.bid.q)..' x';local w=(#qs)*ds*.42+ds
  centre(ui,qs,cx-ds*.6,cy-ds*1.3,ds*2,{.98,.94,.86},UIFont.Large)
  CZ.Die(ui,cx+ds*.1,cy-ds*1.35,ds,tonumber(v.bid.f) or 2,false)
 end
 local st=CZ.DiceStatus(v)
 centre(ui,st,cx,cy-ds*.2,rx*1.7,v.result and green or (v.reveal and amber or gold),UIFont.Medium)
 local info={}
 if v.pot then info[#info+1]=sub(T('PK_pot','POT [A]'),'A',money(v.pot)) end
 if v.total then info[#info+1]=sub(T('DC_ontable','[N] dice on the table'),'N',v.total) end
 if #info>0 then centre(ui,table.concat(info,'   '),cx,cy-ds*.2+lh(UIFont.Medium)+4,rx*1.6,{.95,.92,.82}) end
 -- the seats; when the cups are lifted their dice beside them (those that count lit)
 local sw=math.floor(math.min(area.w*.20,260));local sh=math.floor(math.max(lh()*2+lh(UIFont.Medium)+22,math.min(area.h*.20,110)))
 local f=v.reveal and v.reveal.bid and tonumber(v.reveal.bid.f)
 for _,s in ipairs(v.seats or {}) do
  local x,y=seatXY(v,s.pos,cx,cy,rx+sw*.38,ry+sh*.62)
  x=clamp(x,area.x+sw/2+2,area.x+area.w-sw/2-2);y=clamp(y,area.y+sh/2+2,area.y+area.h-sh/2-2)
  CZ.DiceSeat(ui,v,s,x,y,sw,sh)
  local cups=s.u~=me() and v.reveal and v.reveal.cups and v.reveal.cups[s.u]   -- (mine: in the bar)
  if cups then
   local rs=math.floor(sh*.34);local n=#cups;local w=n*(rs+3)
   local dx,dy=cx-x,cy-y;local ix,iy
   if math.abs(dy)*sw>math.abs(dx)*sh*1.4 then ix=x+sw/2+10;iy=y-rs/2   -- (beside: the middle stays clear)
   else ix=(dx>0) and (x+sw/2+8) or (x-sw/2-8-w);iy=y-rs/2 end
   for i,d in ipairs(cups) do CZ.Die(ui,ix+(i-1)*(rs+3),iy,rs,d,f and (d==f or d==1),f and not (d==f or d==1)) end
  end
 end
 return {x=area.x,y=area.y+area.h+8,w=area.w,h=barH}
end
function CZ.DiceBar(ui,r,mx,my,t)
 local v=Q.view;local s=mySeat(v);local u=me()
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,10,{.08,.04,.02},1);ui:drawRectBorder(r.x,r.y,r.w,r.h,.6,gold[1],gold[2],gold[3])
 local kh=math.floor((r.h-24)/2);local y1,y2=r.y+8,r.y+16+kh
 local sw=math.floor(r.w*.20);local sx=r.x+r.w-sw-10
 goldKey(ui,{x=sx,y=y1,w=sw,h=kh},T('CZ_rl_leave','LEAVE'),function() ask('Leave',{});Q.view=nil;Q.listAt=-100;hideFaces() end,false,false,mx,my)
 goldKey(ui,{x=sx,y=y2,w=sw,h=kh},T('PK_rules','RULES'),function() Q.rules=not Q.rules;sound('Key') end,Q.rules,false,mx,my)
 local ax=r.x+10;local aw=sx-r.x-20
 -- my dice, big (a roll only I see)
 if s and s.dice and #s.dice>0 then
  local ds=math.floor(math.min(r.h-20,(aw*.36)/5-6));local f=v.reveal and v.reveal.bid and tonumber(v.reveal.bid.f) or (v.cur==u and Q.f or nil)
  for i,d in ipairs(s.dice) do CZ.Die(ui,ax+(i-1)*(ds+6),r.y+(r.h-ds)/2,ds,d,f~=nil and (d==f or d==1)) end
  ax=ax+5*(ds+6)+14;aw=sx-ax-10
 end
 if v.cur~=u or v.phase~='play' then
  local msg,col=CZ.DiceStatus(v),P.text
  if v.phase=='play' and v.cur then msg=sub(sub(T('PK_turnof','[NAME] is thinking  [T]'),'NAME',nameOf(v,v.cur)),'T',clock(left(v.turnEnds)))
  elseif v.result then col=green end
  if v.phase=='wait' then msg=msg..'   '..sub(T('DC_stake','Stake [A]'),'A',money(v.stake or 0)) end
  centre(ui,msg,ax+aw/2,r.y+(r.h-lh(UIFont.Medium))/2,aw,col,UIFont.Medium)
  return
 end
 -- my turn: the bid (- / + dice, the face 2..6), BID and LIAR!
 local total=tonumber(v.total) or 0;local b=v.bid
 local nb=D.Next(b,total) or {q=total,f=6}
 Q.q=clamp(Q.q or nb.q,1,math.max(1,total));Q.f=clamp(Q.f or nb.f,2,6)
 local ok=D.Higher({q=Q.q,f=Q.f},b,total)
 centre(ui,sub(T('PK_yourturn','YOUR TURN  [T]'),'T',clock(left(v.turnEnds))),ax+aw/2,y1-2,aw,gold)
 local ky=y1+lh()+2;local kh1=kh-lh()+2
 local qw=math.floor(aw*.30)
 stepper(ui,{x=ax,y=ky,w=qw,h=kh1},sub(T('DC_dice','[N] dice'),'N',Q.q),1,math.max(1,total),1,Q.q,function(n) Q.q=n end,mx,my)
 local fx=ax+qw+12;local fw=aw-qw-12;local fs=math.floor(math.min(kh1,(fw-4*8)/5))
 for i=2,6 do local r2={x=fx+(i-2)*(fs+8),y=ky,w=fs,h=fs}
  CZ.Die(ui,r2.x,r2.y,fs,i,Q.f==i)
  if Q.f==i then ui:drawRectBorder(r2.x-2,r2.y-2,fs+4,fs+4,1,gold[1],gold[2],gold[3]) end
  hit(ui,r2,function() Q.f=i;sound('Key') end) end
 local bw=math.floor((aw-12)/2)
 goldKey(ui,{x=ax,y=y2,w=bw,h=kh},sub(T('DC_bidkey','BID [B]'),'B',bidText({q=Q.q,f=Q.f})),function() ask('Bid',{q=Q.q,f=Q.f}) end,false,not ok,mx,my)
 goldKey(ui,{x=ax+bw+12,y=y2,w=aw-bw-12,h=kh},T('DC_liar','LIAR!'),function() ask('Liar',{}) end,false,b==nil,mx,my,{1,.45,.35})
end
function CZ.DiceRoom(ui,inner,mx,my,t)
 if now()-(Q.seen or 0)>8 then askList(false) end
 if Q.rules then hideFaces();return CZ.DiceRules(ui,inner,mx,my) end
 local bar=CZ.DiceTable(ui,inner,mx,my,t)
 CZ.DiceBar(ui,bar,mx,my,t)
end
function CZ.Dice(ui,area,mx,my,t)
 local v=Q.view
 local title=v and tostring(v.name) or T('CZ_dice','LUCKY DICE')
 local inner=CZ.Cabinet(ui,area,title,t,function(jr)
  Skin.Rounded(ui,jr.x,jr.y,jr.w,jr.h,6,{.02,0,0},1);ui:drawRectBorder(jr.x,jr.y,jr.w,jr.h,.8,1,.3,.25)
  centre(ui,T('BankJackpot','JACKPOT')..'  '..money(B.Jackpot()),jr.x+jr.w/2,jr.y+(jr.h-lh(UIFont.Medium))/2,jr.w-14,{1,.40,.30},UIFont.Medium)
 end)
 if v then return CZ.DiceRoom(ui,inner,mx,my,t) end
 if Q.rules then hideFaces();return CZ.DiceRules(ui,inner,mx,my) end
 hideFaces()
 return CZ.DiceRooms(ui,inner,mx,my,t)
end
PRPGE_PDADice=Q
return Q
