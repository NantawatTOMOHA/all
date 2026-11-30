-- Survivor PDA 1.0.12 (user): the ROULETTE of the LUCKY SURVIVOR casino (Bank > CASINO > LUCKY ONLINE > ROULETTE), played
-- together. The server decides everything (server/PRPGE_BankRoulette.lua, module PRPGERoulette); this page shows:
--   * the ROOMS: every room of the server (name, a lock when it has a password, seats taken / seats), JOIN (the password
--     asked for a locked room) and CREATE (a name, a password or none, the number of seats);
--   * the TABLE of the room: the wheel, the European table with every survivor's chips in their own colour (the room is
--     sent to everyone in it whenever it changes), the time left to bet (chips on and off until it is up), the survivors with their stake,
--     the last numbers; chips placed with a click on a number, a line between numbers (split, street, corner, six line)
--     or an outside box (dozens, columns, red / black, odd / even, 1-18 / 19-36).
if isServer and isServer() and not (isClient and isClient()) then return {} end
local CZ=PRPGE_PDACasino;if type(CZ)~='table' then return {} end
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local TC=require 'PRPGE_TradersClient'
local B=require 'PRPGE_PDABank'
local D=require 'PRPGE_RouletteData'
local U=B.U;local P=PDA.P
local gold,red,green,amber=U.gold,U.red,U.green,U.amber
local line,centre,hit,inside,lh,money,clamp,now,sound=U.line,U.centre,U.hit,U.inside,U.lh,U.money,U.clamp,U.now,U.sound
local right_=U.right
local function T(k,fb) return TC.T and TC.T(k,fb) or fb end
local function sub(s,k,v) local i,j=string.find(s,'['..k..']',1,true);if i then return s:sub(1,i-1)..tostring(v)..s:sub(j+1) end;return s end
local function cas() return B.state and type(B.state.casino)=='table' and B.state.casino or {} end
local function rc() return cas().roulette or {} end
local MODULE='PRPGERoulette'
local Q={list=nil,listAt=-100,view=nil,off=0,chip=nil,ask=nil,maxp=nil,pick=nil,paid=nil,seen=0}
CZ.RouletteState=Q   -- 1.0.12 (gamepad): the controller layer reads the table (Q.g) to offer each bet spot
CZ.roulette=Q
local function ms() local ok,v=pcall(getTimestampMs);return ok and tonumber(v) or 0 end
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function me() local p=U.player and U.player();local ok,u=pcall(function() return p:getUsername() end);return ok and u and tostring(u) or '' end
function CZ.RouletteAsk(cmd,args)
 local p=U.player and U.player();if not p then return false end
 args=args or {}
 if single() then return PRPGE_SP_Roulette and PRPGE_SP_Roulette(p,cmd,args) or false end
 if sendClientCommand then sendClientCommand(p,MODULE,cmd,args);return true end
 return false
end
local ask=CZ.RouletteAsk
----------------------------------------------------------------------------
-- what the server sends
----------------------------------------------------------------------------
local function status(code) B.Status(T(tostring(code),tostring(code)),false);sound('Deny') end
Q.HANDLERS={
 Rooms=function(a)
  Q.list=type(a.rooms)=='table' and a.rooms or {};Q.cfg=a
  if not a.room and Q.view then Q.view=nil end   -- the server no longer has us in a room
 end,
 Room=function(a)
  local old=Q.view;Q.view=a;Q.off=(tonumber(a.now) or ms())-ms();Q.seen=now()
  if not old or old.round~=a.round then Q.paid=nil;Q.mark=nil end
  if a.phase=='spin' and (not old or old.phase~='spin' or old.round~=a.round) then Q.spinAt=now()
   if (tonumber(a.endsAt) or 0)-(tonumber(a.now) or 0)>D.SPIN_MS-1500 then CZ.RouletteSpinSound(true) end end   -- in step with the ball (not when seen late)
  if a.phase~='spin' then CZ.RouletteSpinSound(false) end
 end,
 Result=function(a)
  Q.ask=nil;local info=type(a.info)=='table' and a.info or {}
  if not a.ok then status(a.code);return end
  if info.bal and B.state then B.state.bal=info.bal end
  if a.op=='Bet' then sound('RLChipOn')
   -- the chip shows at once (the room comes again from the server within a quarter of a second)
   local v=Q.view;if v and type(v.bets)=='table' then local c=0;for _,s in ipairs(v.seats or {}) do if s.u==me() then c=s.c end end
    v.bets[#v.bets+1]={u=me(),c=c,k=info.key,a=info.amt} end
  elseif a.op=='Undo' or a.op=='Clear' or a.op=='Take' then if (tonumber(info.back) or 0)>0 then sound('RLChipOff') else sound('Deny') end
   -- the chips leave the table at once (the room comes again from the server within a quarter of a second)
   local v=Q.view;local back=tonumber(info.back) or 0
   if v and type(v.bets)=='table' and back>0 then local keep={}
    for _,b in ipairs(v.bets) do
     if b.u==me() and (a.op=='Clear' or b.k==info.key) then if a.op~='Clear' then local left=(tonumber(b.a) or 0)-back;back=0;if left>0 then b.a=left;keep[#keep+1]=b end end
     else keep[#keep+1]=b end
    end
    v.bets=keep
   end
  elseif a.op=='Leave' then Q.view=nil;Q.listAt=-100;CZ.RouletteSpinSound(false)
  elseif a.op=='Create' or a.op=='Join' then sound('TradeBuy');Q.pick=nil;Q.form=nil end
 end,
 Paid=function(a)
  Q.paid=a;if a.bal and B.state then B.state.bal=a.bal end
  local won=tonumber(a.won) or 0
  if won>0 then sound('SlotWin');B.burst(nil,nil,won>=(tonumber(a.st) or 0)*10 and 60 or 24,'Coin') else sound('Deny') end
 end,
}
function Q.OnServer(module,command,args)
 if module~=MODULE then return end
 local h=Q.HANDLERS[command];if h then local ok,err=pcall(h,type(args)=='table' and args or {});if not ok then print('[PRPGE Roulette] '..tostring(command)..': '..tostring(err)) end end
end
if Events and Events.OnServerCommand then Events.OnServerCommand.Add(Q.OnServer) end
-- the wheel's sound: PRPGE_PDA_RLSpin is as long as the spin (D.SPIN_MS) and follows the ball (fast, slower, the drop,
-- the bounces, the ball settles); started when the spin starts, stopped by its handle when the room or the page goes
local spinH,spinSeen=nil,0
function CZ.RouletteSpinSound(on)
 local sm=getSoundManager and getSoundManager()
 if not on then if spinH and sm then pcall(function() sm:stopUISound(spinH) end) end;spinH=nil;return end
 if spinH or not sm then return end
 if PDA.Option and PDA.SOUNDS and PDA.Option('PDASounds')==PDA.SOUNDS.OFF then return end
 local ok,h=pcall(function() return sm:playUISound('PRPGE_PDA_RLSpin') end)
 if ok and h and h~=-1 and h~=0 then spinH=h;spinSeen=now()
  local okA,Au=pcall(require,'RPG_Client_ModAudio');local v=okA and type(Au)=='table' and Au.getVolume and Au.getVolume() or 1
  if v<1 then pcall(function() local e=sm:getUIEmitter();if e then e:setVolume(h,v) end end) end
 end
end
-- a spin sound whose page is no longer drawn (the PDA closed, another page) stops (nothing to do without one)
do local okT,Tick=pcall(require,'PRPGE_Tick');if okT and type(Tick)=='table' and Tick.Add then Tick.Add(function() if spinH and now()-spinSeen>.6 then CZ.RouletteSpinSound(false) end end,15,'RouletteSpin') end end
-- time left of the room's phase (the server's clock, real seconds)
local function left() local v=Q.view;if not v then return 0 end;return math.max(0,((tonumber(v.endsAt) or 0)-(ms()+Q.off))/1000) end
local function mine() local v=Q.view;local u=me();for _,s in ipairs(v and v.seats or {}) do if s.u==u then return s end end end
----------------------------------------------------------------------------
-- small pieces
----------------------------------------------------------------------------
local function goldKey(ui,r,label,fn,on,disabled,mx,my,c)
 c=c or gold;local hov=inside(mx,my,r) and not disabled
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,8,disabled and {.10,.05,.05} or (on and {.40,.14,.06}) or hov and {.34,.10,.08} or {.20,.05,.05},1)
 ui:drawRectBorder(r.x,r.y,r.w,r.h,disabled and .25 or (on or hov) and 1 or .6,c[1],c[2],c[3])
 centre(ui,label,r.x+r.w/2,r.y+(r.h-lh(UIFont.Medium))/2,r.w-10,disabled and {.45,.36,.30} or c,UIFont.Medium)
 if not disabled then hit(ui,r,fn) end
end
local circle
local function disk(ui,x,y,r,c,a)
 if circle==nil then circle=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_Circle.png') or false end
 if circle then ui:drawTextureScaled(circle,x-r,y-r,r*2,r*2,a or 1,c[1],c[2],c[3]) else Skin.Rounded(ui,x-r,y-r,r*2,r*2,r,c,a or 1) end
end
local NUMCOL={red={.78,.10,.10},black={.08,.08,.10},green={.05,.50,.22}}
local FELT={.04,.30,.16}
local function short(v) v=tonumber(v) or 0;if v>=1000000 then return math.floor(v/100000)/10 ..'M' end;if v>=1000 then return math.floor(v/100)/10 ..'K' end;return tostring(v) end
local CHIPS={10,25,50,100,250,500,1000,5000}
function CZ.RouletteChips()
 local c=rc();local lo,hi=tonumber(c.min) or 10,tonumber(c.max) or 5000;local out={}
 for _,v in ipairs(CHIPS) do if v>=lo and v<=hi then out[#out+1]=v end end
 if #out==0 then out[1]=lo end
 return out
end
local function chip()
 local list=CZ.RouletteChips();for _,v in ipairs(list) do if v==Q.chip then return v end end
 Q.chip=list[1];return Q.chip
end
----------------------------------------------------------------------------
-- the table: where each bet sits and which bet a point of the table is
----------------------------------------------------------------------------
-- g = {x,y,cw,ch,zw,ow}: the number grid starts at x (after the zero, zw wide), 12 columns cw, 3 rows ch; the dozens
-- row (ch*.7) and the outside row (ch*.7) under it; the column boxes (2 TO 1) right of the grid
local function gridOf(r)
 local cw=math.floor(r.w/14.1);local zw=math.floor(cw*1.1);local ch=math.floor(math.min(r.h/(3+1.4),cw*1.45))
 local tw=zw+cw*13;local x=r.x+math.floor((r.w-tw)/2)+zw
 return {x=x,y=r.y,cw=cw,ch=ch,zw=zw,oh=math.floor(ch*.7)}
end
CZ.RouletteGrid=gridOf
-- the centre of number n's box (n = 0: the zero)
local function numXY(g,n)
 if n==0 then return g.x-g.zw/2,g.y+g.ch*1.5 end
 return g.x+(D.Col(n)-.5)*g.cw,g.y+(3-D.Row(n)+.5)*g.ch
end
local OUTSIDE={'low','even','red','black','odd','high'}
-- where a bet's chips are drawn
function CZ.RouletteSpot(g,key)
 local k,a,b=key:match('^(%a+):(%d+)%-(%d+)$');if not k then k,a=key:match('^(%a+):(%d+)$') end;if not k then k=key end
 a=tonumber(a);b=tonumber(b)
 if k=='s' then return numXY(g,a) end
 if k=='sp' then
  if a==0 then local _,y=numXY(g,b);return g.x-g.cw*.08,y end
  local x1,y1=numXY(g,a);local x2,y2=numXY(g,b);return (x1+x2)/2,(y1+y2)/2
 end
 if k=='st' then local x=numXY(g,a);return x,g.y+g.ch*2.94 end
 if k=='l' then local x=numXY(g,a);return x+g.cw/2,g.y+g.ch*2.94 end
 if k=='c' then local x,y=numXY(g,a);return x+g.cw/2,y-g.ch/2 end
 if k=='tr' then return g.x-g.cw*.08,g.y+g.ch*(a==1 and 2 or 1) end
 if k=='ff' then return g.x-g.cw*.08,g.y+g.ch*2.94 end
 if k=='d' then return g.x+(a-.5)*4*g.cw,g.y+g.ch*3+g.oh/2 end
 if k=='col' then return g.x+12.5*g.cw,g.y+(3-a+.5)*g.ch end
 for i,o in ipairs(OUTSIDE) do if o==k then return g.x+(i-.5)*2*g.cw,g.y+g.ch*3+g.oh*1.5 end end
 return g.x,g.y
end
-- the bet under a point (nil = none): near a line between numbers it is the split / corner / street / six line
function CZ.RouletteKeyAt(g,px,py)
 local fx,fy=(px-g.x)/g.cw,(py-g.y)/g.ch;local E=.24
 if fx<0 then   -- the zero box, its edge with the first column
  if fx>=-E and fy>=0 and fy<3 then
   local rt=math.floor(fy);local ey=fy-rt
   if ey<E and rt>0 then return rt==1 and 'tr:2' or 'tr:1' end
   if ey>1-E and rt<2 then return rt==0 and 'tr:2' or 'tr:1' end
   if ey>1-E and rt==2 then return 'ff' end
   return 'sp:0-'..(3-rt)
  end
  if px>=g.x-g.zw and fy>=0 and fy<3 then return 's:0' end
  return nil
 end
 if fy>=0 and fy<3 and fx<12 then
  local c=math.floor(fx)+1;local rt=math.floor(fy);local row=3-rt;local n=3*(c-1)+row
  local ex,ey=fx-(c-1),fy-rt
  local h=(ex<E and c>1 and -3) or (ex>1-E and c<12 and 3) or 0
  local street=ey>1-E and rt==2
  local v=(ey<E and rt>0 and 1) or (ey>1-E and rt<2 and -1) or 0
  if street then
   if h~=0 then local a=math.min(n,n+h);return 'l:'..a end
   return 'st:'..n
  end
  if h~=0 and v~=0 then local a=math.min(n,n+h);if v<0 then a=a-1 end;return 'c:'..a end
  if h~=0 then local a,b=math.min(n,n+h),math.max(n,n+h);return 'sp:'..a..'-'..b end
  if v~=0 then local a,b=math.min(n,n+v),math.max(n,n+v);return 'sp:'..a..'-'..b end
  return 's:'..n
 end
 if fx>=12 and fx<13 and fy>=0 and fy<3 then return 'col:'..(3-math.floor(fy)) end
 local oy=(py-g.y-g.ch*3)/g.oh
 if fx>=0 and fx<12 and oy>=0 and oy<1 then return 'd:'..(math.floor(fx/4)+1) end
 if fx>=0 and fx<12 and oy>=1 and oy<2 then return OUTSIDE[math.floor(fx/2)+1] end
 return nil
end
local OUTLBL={low='1-18',even='CZ_rl_even',red='',black='',odd='CZ_rl_odd',high='19-36'}
local OUTFB={even='EVEN',odd='ODD'}
function CZ.RouletteTable(ui,r,mx,my,t)
 local g=gridOf(r);Q.g=g;Q.mx,Q.my=mx,my
 local tw=g.zw+g.cw*13;local th=g.ch*3+g.oh*2
 Skin.Rounded(ui,g.x-g.zw-8,g.y-8,tw+16,th+16,10,{.30,.18,.06},1);Skin.Rounded(ui,g.x-g.zw-4,g.y-4,tw+8,th+8,8,FELT,1)
 -- hovered bet: its numbers light up
 local hk=Q.view and Q.view.phase=='bet' and inside(mx,my,{x=g.x-g.zw,y=g.y,w=tw,h=th}) and CZ.RouletteKeyAt(g,mx,my) or nil
 local lit={};if hk then for _,n in ipairs(D.Numbers(hk) or {}) do lit[n]=true end end
 local litC=Q.take and {1,.35,.3} or {1,1,.8}
 local win=Q.view and Q.view.phase=='result' and tonumber(Q.view.num) or nil
 local pul=PDA.Animated() and (.5+.5*math.sin(t*6)) or 1
 local function box(x,y,w,h,c,label,on,lc,font)
  ui:drawRect(x+1,y+1,w-2,h-2,1,c[1],c[2],c[3]);ui:drawRectBorder(x,y,w,h,.8,.92,.86,.62)
  if on then ui:drawRect(x+1,y+1,w-2,h-2,.30,litC[1],litC[2],litC[3]) end
  if label and label~='' then centre(ui,label,x+w/2,y+(h-lh(font))/2,w-4,lc or {.95,.92,.82},font) end
 end
 -- zero, the numbers, 2 TO 1
 box(g.x-g.zw,g.y,g.zw,g.ch*3,NUMCOL.green,'0',lit[0] or win==0,nil,UIFont.Medium)
 for n=1,36 do local x,y=numXY(g,n);box(x-g.cw/2,y-g.ch/2,g.cw,g.ch,NUMCOL[D.Colour(n)],tostring(n),lit[n] or win==n,nil,UIFont.Medium) end
 if win then local x,y=numXY(g,win);local w=(win==0) and g.zw or g.cw;local h=(win==0) and g.ch*3 or g.ch
  ui:drawRectBorder(x-w/2-2,y-h/2-2,w+4,h+4,pul,1,.85,.3);ui:drawRectBorder(x-w/2-3,y-h/2-3,w+6,h+6,pul*.6,1,.85,.3) end
 for c=1,3 do local key='col:'..c;box(g.x+12*g.cw,g.y+(3-c)*g.ch,g.cw,g.ch,FELT,T('CZ_rl_2to1','2 TO 1'),hk==key) end
 -- dozens and the outside bets
 local dz={T('CZ_rl_d1','1st 12'),T('CZ_rl_d2','2nd 12'),T('CZ_rl_d3','3rd 12')}
 for d=1,3 do local key='d:'..d;box(g.x+(d-1)*4*g.cw,g.y+g.ch*3,g.cw*4,g.oh,FELT,dz[d],hk==key) end   -- (Kahlua: a concatenation in a comparison as the last argument passed an extra value)
 for i,o in ipairs(OUTSIDE) do
  local x,y=g.x+(i-1)*2*g.cw,g.y+g.ch*3+g.oh
  local lbl=OUTLBL[o];if OUTFB[o] then lbl=T(lbl,OUTFB[o]) end
  box(x,y,g.cw*2,g.oh,FELT,lbl,hk==o)
  if o=='red' or o=='black' then local s=g.oh*.32;local cx,cy=x+g.cw,y+g.oh/2
   ui:drawPolygon(nil,cx-s*1.6,cy,cx,cy-s,cx+s*1.6,cy,cx,cy+s,NUMCOL[o][1]*(o=='black' and 1 or 1.15),NUMCOL[o][2],NUMCOL[o][3],1) end
 end
 -- every survivor's chips (one colour each; several survivors on one bet side by side; yours with a gold ring)
 local v=Q.view;local u=me();local cr=math.max(7,math.floor(g.cw*.26))
 local at={}
 for _,b in ipairs(v and v.bets or {}) do
  local x,y=CZ.RouletteSpot(g,tostring(b.k));local key=tostring(b.k);local i=at[key] or 0;at[key]=i+1
  x=x+i*cr*.55;y=y-i*cr*.35
  local sc=D.SEAT[tonumber(b.c) or 1] or D.SEAT[1]
  disk(ui,x+1,y+2,cr,{0,0,0},.45);disk(ui,x,y,cr,sc,1);disk(ui,x,y,cr*.72,{.96,.94,.88},1)
  if b.u==u then ui:drawRectBorder(x-cr-1,y-cr-1,cr*2+2,cr*2+2,.9,gold[1],gold[2],gold[3]) end
  centre(ui,short(b.a),x,y-lh()/2,cr*1.4,{sc[1]*.55,sc[2]*.55,sc[3]*.55})
 end
 -- a click: a chip on that bet
 if v and v.phase=='bet' then hit(ui,{x=g.x-g.zw,y=g.y,w=tw,h=th},function()
  local key=CZ.RouletteKeyAt(g,Q.mx or -1,Q.my or -1)
  if key then if Q.take then CZ.RouletteTake(key) else CZ.RouletteBet(key) end end end,true) end
 -- what the hovered bet pays
 if Q.take and v and v.phase=='bet' then line(ui,T('CZ_rl_takehint','Click a bet to take your chips off'),g.x-g.zw,g.y+th+12,tw*.5,{1,.45,.4})
 elseif hk then local s=sub(T('CZ_rl_pays','pays [N] to 1'),'N',math.floor(D.Odds(hk)+.5));line(ui,s,g.x-g.zw,g.y+th+12,tw*.5,{.95,.88,.6}) end
 return {x=g.x-g.zw,y=g.y,w=tw,h=th}
end
-- REMOVE: a click on a bet takes your chips there back (one chip of the chosen value, or what is left)
function CZ.RouletteTake(key)
 local v=Q.view;if not v or v.phase~='bet' then return end
 local have=0;for _,b in ipairs(v.bets or {}) do if b.u==me() and b.k==key then have=have+(tonumber(b.a) or 0) end end
 if have<=0 then sound('Deny');return end
 ask('Take',{key=key,amt=math.min(have,chip())})
end
function CZ.RouletteBet(key)
 local v=Q.view;if not v or v.phase~='bet' then return end
 local c=chip();local bal=tonumber(B.state and B.state.bal) or 0
 if bal<c then B.Status(T('BankNoFunds','Not enough money in the bank'),false);sound('Deny');return end
 ask('Bet',{key=key,amt=c})
end
----------------------------------------------------------------------------
-- the wheel (37 pockets in the European order), the ball and the number
----------------------------------------------------------------------------
local TWO=math.pi*2
local function pocketAngle(n) return ((D.POS[n] or 1)-1)/37*TWO-math.pi/2 end
-- the wheel's turn at k (0 .. 1 of the spin): 2.5 turns, slowing to a stop
function CZ.RouletteRot(k) return (1-(1-k)^2)*TWO*2.5 end
-- the ball against the wheel at k: (angle from its pocket, radius as a share of the wheel). User: more turns and more
-- speed - 16 turns the other way, fast at first (about 4.5 a second), slowing; it leaves the rim at 60 %, hits the
-- deflectors, bounces three times between the pockets (each lower) and sits in its pocket from 90 %
D.BALL_TURNS=16
function CZ.RouletteBall(k)
 local q=math.min(1,k/.9);local e=1-(1-q)^2.6
 local rel=(1-e)*(-TWO*D.BALL_TURNS)
 local rf=.97
 if k>=.60 and k<.68 then rf=.97-(k-.60)/.08*.12
 elseif k>=.68 and k<.90 then local f=(k-.68)/.22;rf=.85+.09*math.abs(math.sin((k-.68)*math.pi/.075))*(1-f)
 elseif k>=.90 then rf=.85 end
 return rel,rf
end
function CZ.RouletteWheel(ui,cx,cy,R,t)
 local v=Q.view;local phase=v and v.phase or 'bet'
 local spinT=(tonumber(v and v.spin) or D.SPIN_MS)/1000
 local k=1;if phase=='spin' then k=clamp(1-left()/spinT,0,1);spinSeen=now() end
 local anim=PDA.Animated()
 local rot=(phase~='bet' and anim) and CZ.RouletteRot(k) or 0
 if phase=='bet' and anim then rot=t*.15 end
 -- the bowl
 disk(ui,cx,cy,R+8,{.30,.18,.06},1);disk(ui,cx,cy,R+3,{.55,.38,.12},1)
 local ro,ri=R,R*.70
 for i,n in ipairs(D.WHEEL) do
  local a1=(i-1.5)/37*TWO-math.pi/2+rot;local a2=(i-.5)/37*TWO-math.pi/2+rot
  local c=NUMCOL[D.Colour(n)]
  ui:drawPolygon(nil,cx+math.cos(a1)*ri,cy+math.sin(a1)*ri,cx+math.cos(a1)*ro,cy+math.sin(a1)*ro,cx+math.cos(a2)*ro,cy+math.sin(a2)*ro,cx+math.cos(a2)*ri,cy+math.sin(a2)*ri,c[1],c[2],c[3],1)
  if R>=150 then local am=(a1+a2)/2;local tr=R*.86;centre(ui,tostring(n),cx+math.cos(am)*tr,cy+math.sin(am)*tr-lh()/2,30,{.95,.92,.82}) end   -- only when the pockets have room
 end
 disk(ui,cx,cy,ri,{.32,.20,.08},1);disk(ui,cx,cy,ri*.80,{.55,.38,.12},1);disk(ui,cx,cy,ri*.22,gold,1)
 for i=0,3 do local a=i*math.pi/2+rot;ui:drawPolygon(nil,cx+math.cos(a)*ri*.2,cy+math.sin(a)*ri*.2,cx+math.cos(a+.08)*ri*.75,cy+math.sin(a+.08)*ri*.75,cx+math.cos(a)*ri*.78,cy+math.sin(a)*ri*.78,cx+math.cos(a-.08)*ri*.75,cy+math.sin(a-.08)*ri*.75,gold[1],gold[2],gold[3],1) end
 -- the ball: round the rim the other way, slowing, dropping into the number's pocket
 local num=v and tonumber(v.num)
 if num and phase=='result' then local c=NUMCOL[D.Colour(num)];local hr=ri*.42
  disk(ui,cx,cy,hr+3,gold,1);disk(ui,cx,cy,hr,c,1);centre(ui,tostring(num),cx,cy-lh(UIFont.Large)/2,hr*1.8,{1,1,1},UIFont.Large) end
 if num and (phase=='spin' or phase=='result') then
  local rel,rf=CZ.RouletteBall(anim and k or 1)
  local ba=pocketAngle(num)+rel+rot;local br=R*rf
  disk(ui,cx+math.cos(ba)*br,cy+math.sin(ba)*br,math.max(4,R*.055),{.96,.96,.98},1)
 end
end
----------------------------------------------------------------------------
-- the rooms
----------------------------------------------------------------------------
-- a password field: stars by default (user), SHOW / HIDE beside it
Q.showPw=false
local function masked(f,on) if f and f.prpgeMasked~=on then if f.setMasked then pcall(f.setMasked,f,on) end;f.prpgeMasked=on end end
local function pwField(ui,f,r,mx,my)
 local kw=math.min(110,math.floor(r.w*.28))
 masked(f,not Q.showPw);U.place(f,ui,{x=r.x,y=r.y,w=r.w-kw-8,h=r.h})
 goldKey(ui,{x=r.x+r.w-kw,y=r.y,w=kw,h=r.h},Q.showPw and T('CZ_rl_hide','HIDE') or T('CZ_rl_show','SHOW'),function() Q.showPw=not Q.showPw;sound('Key') end,Q.showPw,false,mx,my)
end
local function askList(force) if force or now()-Q.listAt>3 then Q.listAt=now();ask('List',{}) end end
local function stepper(ui,r,value,lo,hi,fn,mx,my)
 local bw=r.h
 goldKey(ui,{x=r.x,y=r.y,w=bw,h=r.h},'-',function() fn(math.max(lo,value-1));sound('Key') end,false,value<=lo,mx,my)
 Skin.Rounded(ui,r.x+bw+6,r.y,r.w-2*bw-12,r.h,6,P.well,1);centre(ui,tostring(value),r.x+r.w/2,r.y+(r.h-lh(UIFont.Medium))/2,r.w-2*bw-16,P.text,UIFont.Medium)
 goldKey(ui,{x=r.x+r.w-bw,y=r.y,w=bw,h=r.h},'+',function() fn(math.min(hi,value+1));sound('Key') end,false,value>=hi,mx,my)
end
function CZ.RouletteRooms(ui,inner,mx,my,t)
 askList(false)
 local gap=16;local lw=math.floor(inner.w*.58);local rw=inner.w-lw-gap
 -- the rooms of the server
 local L={x=inner.x,y=inner.y,w=lw,h=inner.h}
 Skin.Rounded(ui,L.x,L.y,L.w,L.h,10,{.10,.02,.03},1);ui:drawRectBorder(L.x,L.y,L.w,L.h,.7,gold[1],gold[2],gold[3])
 line(ui,T('CZ_rl_rooms','ROOMS'),L.x+14,L.y+10,L.w*.5,gold,UIFont.Medium)
 goldKey(ui,{x=L.x+L.w-130,y=L.y+8,w=118,h=lh()+10},T('CZ_rl_refresh','REFRESH'),function() askList(true);sound('Key') end,false,false,mx,my)
 local y=L.y+lh(UIFont.Medium)+24;local rh=lh()*2+20
 local list=Q.list or {}
 if #list==0 then centre(ui,Q.list and T('CZ_rl_none','No room yet: create the first one') or T('CZ_rl_loading','Asking the server...'),L.x+L.w/2,y+20,L.w-30,P.muted) end
 for _,rm in ipairs(list) do
  if y+rh>L.y+L.h-8 then break end
  local r={x=L.x+12,y=y,w=L.w-24,h=rh};local sel=Q.pick==rm.id;local hov=inside(mx,my,r)
  Skin.Rounded(ui,r.x,r.y,r.w,r.h,8,sel and {.34,.10,.08} or hov and {.24,.07,.07} or {.16,.04,.05},1)
  ui:drawRectBorder(r.x,r.y,r.w,r.h,sel and 1 or .45,gold[1],gold[2],gold[3])
  local full=(tonumber(rm.n) or 0)>=(tonumber(rm.max) or 0)
  local ix=r.x+12;if rm.lock and U.glyph then U.glyph(ui,'Lock',ix,r.y+8,lh(UIFont.Medium),amber,1);ix=ix+lh(UIFont.Medium)+6 end
  line(ui,tostring(rm.name),ix,r.y+8,r.w*.62-(ix-r.x-12),gold,UIFont.Medium)
  line(ui,sub(T('CZ_rl_host','Host: [NAME]'),'NAME',tostring(rm.owner or '')),r.x+12,r.y+lh(UIFont.Medium)+12,r.w*.62,P.muted)
  local seats=sub(sub(T('CZ_rl_seats','[N] / [M] seats'),'N',rm.n or 0),'M',rm.max or 0)
  line(ui,seats,r.x+r.w*.66,r.y+8,r.w*.32,full and red or green)
  line(ui,rm.lock and T('CZ_rl_locked','Password') or T('CZ_rl_open','Open'),r.x+r.w*.66,r.y+lh(UIFont.Medium)+12,r.w*.32,rm.lock and amber or P.muted)
  if not full then hit(ui,r,function()
   if rm.lock then Q.pick=rm.id;sound('Key') else Q.ask=now();ask('Join',{id=rm.id}) end end) end
  y=y+rh+8
 end
 -- a locked room: its password
 local R={x=L.x+L.w+gap,y=inner.y,w=rw,h=inner.h}
 Skin.Rounded(ui,R.x,R.y,R.w,R.h,10,{.10,.02,.03},1);ui:drawRectBorder(R.x,R.y,R.w,R.h,.7,gold[1],gold[2],gold[3])
 local x0,w0=R.x+16,R.w-32;local yy=R.y+10;local fh=lh(UIFont.Medium)+12
 if Q.pick then
  local rm;for _,o in ipairs(list) do if o.id==Q.pick then rm=o end end
  if not rm then Q.pick=nil else
   line(ui,T('CZ_rl_join','JOIN A ROOM'),x0,yy,w0,gold,UIFont.Medium);yy=yy+lh(UIFont.Medium)+10
   line(ui,tostring(rm.name),x0,yy,w0,P.text,UIFont.Medium);yy=yy+lh(UIFont.Medium)+12
   line(ui,T('CZ_rl_pw','Password'),x0,yy,w0,P.muted);yy=yy+lh()+4
   local f=U.field('rlJoinPw',16);pwField(ui,f,{x=x0,y=yy,w=w0,h=fh},mx,my);yy=yy+fh+14
   local kw=math.floor((w0-10)/2)
   goldKey(ui,{x=x0,y=yy,w=kw,h=fh},T('CZ_rl_joinkey','JOIN'),function() Q.ask=now();ask('Join',{id=rm.id,pw=U.fieldText(f)}) end,false,Q.ask~=nil,mx,my)
   goldKey(ui,{x=x0+kw+10,y=yy,w=w0-kw-10,h=fh},T('CZ_b_close','CLOSE'),function() Q.pick=nil;sound('Key') end,false,false,mx,my)
   return
  end
 end
 -- a new room
 line(ui,T('CZ_rl_create','CREATE A ROOM'),x0,yy,w0,gold,UIFont.Medium);yy=yy+lh(UIFont.Medium)+12
 line(ui,T('CZ_rl_name','Room name'),x0,yy,w0,P.muted);yy=yy+lh()+4
 local fn=U.field('rlName',24);U.place(fn,ui,{x=x0,y=yy,w=w0,h=fh});yy=yy+fh+10
 line(ui,T('CZ_rl_pwopt','Password (empty = open to all)'),x0,yy,w0,P.muted);yy=yy+lh()+4
 local fp=U.field('rlPw',16);pwField(ui,fp,{x=x0,y=yy,w=w0,h=fh},mx,my);yy=yy+fh+10
 local hi=tonumber(rc().maxp) or tonumber(Q.cfg and Q.cfg.maxp) or 8
 Q.maxp=clamp(Q.maxp or hi,1,hi)
 line(ui,T('CZ_rl_maxp','Seats'),x0,yy,w0,P.muted);yy=yy+lh()+4
 stepper(ui,{x=x0,y=yy,w=math.min(w0,240),h=fh},Q.maxp,1,hi,function(n) Q.maxp=n end,mx,my);yy=yy+fh+16
 local kh=math.max(lh(UIFont.Large)+lh()+14,fh*2)
 CZ.BigKey(ui,{x=x0,y=yy,w=w0,h=kh},T('CZ_rl_createkey','CREATE'),sub(sub(T('CZ_rl_limits','Bets [MIN] to [MAX] a round'),'MIN',money(rc().min or 10)),'MAX',money(rc().max or 0)),Q.ask==nil,Q.ask~=nil,
  function() Q.ask=now();sound('Key');ask('Create',{name=U.fieldText(fn),pw=U.fieldText(fp),max=Q.maxp}) end,mx,my,t)
 yy=yy+kh+12
 for _,s in ipairs(U.wrap and U.wrap(sub(T('CZ_rl_note2','The wheel spins every [S] seconds. Put chips on or take them off until the time is up: the chips on the table then play.'),'S',tonumber(rc().bet) or 30),w0) or {}) do
  if yy+lh()>R.y+R.h-8 then break end;line(ui,s,x0,yy,w0,P.muted);yy=yy+lh()+2 end
end
----------------------------------------------------------------------------
-- the room: wheel, table, survivors, chips, keys
----------------------------------------------------------------------------
local function clock(s) s=math.ceil(s);return string.format('%d:%02d',math.floor(s/60),s-math.floor(s/60)*60) end
function CZ.RouletteRoom(ui,inner,mx,my,t)
 local v=Q.view;if now()-(Q.seen or 0)>8 then askList(false) end
 local s=mine();local u=me()
 -- left: the wheel, the phase, the survivors
 local ww=math.floor(math.min(inner.w*.26,inner.h*.44));local R=math.floor(ww/2)-10
 local lw=math.floor(math.max(ww,inner.w*.24))
 local cx,cy=inner.x+lw/2,inner.y+R+12
 CZ.RouletteWheel(ui,cx,cy,R,t)
 local y=cy+R+22
 local lt=left();local msg,col
 if v.phase=='bet' then msg=sub(T('CZ_rl_bets','PLACE YOUR BETS  [T]'),'T',clock(lt));col=lt<6 and amber or green
 elseif v.phase=='spin' then msg=T('CZ_rl_nomore','NO MORE BETS');col=amber
 else local n=tonumber(v.num) or 0;msg=sub(T('CZ_rl_number','NUMBER [N]'),'N',n);col=NUMCOL[D.Colour(n)]==NUMCOL.black and {.9,.9,.9} or (n==0 and green or {1,.35,.3}) end
 ww=lw
 centre(ui,msg,cx,y,ww,col,UIFont.Medium);y=y+lh(UIFont.Medium)+6
 if v.phase=='result' and Q.paid and Q.paid.round==v.round then
  local won=tonumber(Q.paid.won) or 0;local st=tonumber(Q.paid.st) or 0
  centre(ui,won>0 and ('+'..money(won)) or ('-'..money(st)),cx,y,ww,won>0 and green or red,UIFont.Large);y=y+lh(UIFont.Large)+6
 elseif v.phase=='result' then centre(ui,T('CZ_rl_sat','You sat this round out'),cx,y,ww,P.muted);y=y+lh()+6 end
 local hx=inner.x+4
 -- the survivors at the table
 line(ui,sub(sub(T('CZ_rl_players','AT THE TABLE  [N] / [M]'),'N',#(v.seats or {})),'M',v.max or 0),hx,y,ww,gold);y=y+lh()+6
 for _,p in ipairs(v.seats or {}) do
  if y+lh()>inner.y+inner.h then break end
  local sc=D.SEAT[tonumber(p.c) or 1] or D.SEAT[1];disk(ui,hx+8,y+lh()/2,7,sc,1)
  line(ui,tostring(p.n)..(p.u==u and ('  '..T('CZ_rl_you','(you)')) or ''),hx+22,y,ww*.52,p.u==u and gold or P.text)
  local right=(v.phase=='result' and p.w and p.w>0) and ('+'..money(p.w)) or ((tonumber(p.st) or 0)>0 and money(p.st) or '-')
  line(ui,right,hx+ww*.58,y,ww*.26,(v.phase=='result' and p.w and p.w>0) and green or P.text)
  y=y+lh()+2
 end
 -- right: the table, the chips and the keys
 local tx=inner.x+ww+16;local tw=inner.x+inner.w-tx
 local kh=math.max(lh(UIFont.Medium)+16,math.floor(inner.h*.10))
 local rad=24   -- the most a chip takes (the room left for the table)
 local tableH=inner.h-(rad*2+20)-kh-lh()-40
 local tr=CZ.RouletteTable(ui,{x=tx,y=inner.y+6,w=tw,h=tableH},mx,my,t)
 -- the last numbers, right under the table (the newest first)
 do local hs=lh()+4;local hist=v.hist or {};local n=math.min(#hist,12);local hy=tr.y+tr.h+10
  local x=tr.x+tr.w-n*(hs+3)
  if n>0 then right_(ui,T('CZ_rl_last','LAST NUMBERS'),x-10,hy+2,tw*.3,P.muted) end
  for i=1,n do local num=hist[i];local c=NUMCOL[D.Colour(num)];local bx=x+(i-1)*(hs+3)
   ui:drawRect(bx,hy,hs,hs,1,c[1],c[2],c[3]);ui:drawRectBorder(bx,hy,hs,hs,i==1 and 1 or .6,i==1 and 1 or .92,i==1 and .85 or .86,i==1 and .3 or .62)
   centre(ui,tostring(num),bx+hs/2,hy+2,hs,{.95,.92,.82}) end
 end
 local yb=tr.y+tr.h+lh()+22
 -- the chips
 local list=CZ.RouletteChips();local c=chip();rad=clamp(math.floor(tw*.55/(#list*2.4)),16,24);local cx0=tx+rad+6
 for i,val in ipairs(list) do local x=cx0+(i-1)*rad*2.4;local cr={x=x-rad,y=yb,w=2*rad,h=2*rad}
  CZ.Chip(ui,x,yb+rad,rad,val,val==c,inside(mx,my,cr),t);hit(ui,cr,function() Q.chip=val;sound('Key') end) end
 local myStake=tonumber(s and s.st) or 0
 local info=sub(T('CZ_rl_stake','Your bets: [A]'),'A',money(myStake))..'    '..sub(T('CZ_rl_limit','table limit [MAX]'),'MAX',money(v.tmax or 0))
 line(ui,info,cx0+#list*rad*2.4,yb+rad-lh()/2,tw-(#list*rad*2.4)-20,P.text)
 yb=yb+rad*2+12
 local betting=v.phase=='bet'
 local n=4;local kw=math.floor((tw-12*(n-1))/n)
 goldKey(ui,{x=tx,y=yb,w=kw,h=kh},T('CZ_rl_undo','UNDO'),function() ask('Undo',{}) end,false,not betting or myStake<=0,mx,my)
 goldKey(ui,{x=tx+(kw+12),y=yb,w=kw,h=kh},T('CZ_rl_clear','CLEAR'),function() ask('Clear',{}) end,false,not betting or myStake<=0,mx,my)
 if not betting or myStake<=0 then Q.take=false end
 goldKey(ui,{x=tx+2*(kw+12),y=yb,w=kw,h=kh},Q.take and T('CZ_rl_take_on','REMOVE  (on)') or T('CZ_rl_take','REMOVE'),function() Q.take=not Q.take;sound('Key') end,Q.take,not betting or myStake<=0,mx,my,{1,.45,.4})
 goldKey(ui,{x=tx+3*(kw+12),y=yb,w=tw-3*(kw+12),h=kh},T('CZ_rl_leave','LEAVE'),function() ask('Leave',{}) end,false,false,mx,my)
end
function CZ.RouletteBusy() return Q.view~=nil and Q.view.phase=='spin' end
function CZ.Roulette(ui,area,mx,my,t)
 local v=Q.view
 local title=v and tostring(v.name) or T('CZ_roulette','ROULETTE')
 local inner=CZ.Cabinet(ui,area,title,t,function(jr)
  Skin.Rounded(ui,jr.x,jr.y,jr.w,jr.h,6,{.02,0,0},1);ui:drawRectBorder(jr.x,jr.y,jr.w,jr.h,.8,1,.3,.25)
  centre(ui,T('BankJackpot','JACKPOT')..'  '..money(B.Jackpot()),jr.x+jr.w/2,jr.y+(jr.h-lh(UIFont.Medium))/2,jr.w-14,{1,.40,.30},UIFont.Medium)
 end)
 if v then return CZ.RouletteRoom(ui,inner,mx,my,t) end
 return CZ.RouletteRooms(ui,inner,mx,my,t)
end
PRPGE_PDARoulette=Q
return Q
