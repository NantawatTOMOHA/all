-- Survivor PDA: following an A-LIFE CONTRACT without the PDA open (Operations > A-LIFE CONTRACTS > TRACK).
--  * on the HUD, beside the player card: the job, the distance and an arrow that turns with the game's view toward
--    where to go now (the giver, the place to look, the target, home);
--  * on the game's world map while it is open: a marker on that place (added when the map opens, taken off when it
--    closes, so it never stays in your own map notes).
-- The tracked job is a PDA preference (jobtrack: its id; 0 = none). Nothing is decided here.
if not ISUIElement then pcall(require,'ISUI/ISUIElement') end
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local JC=require 'PRPGE_ALifeJobsClient'
local Sex=require 'PRPGE_ALifeSex'
local H={}
local function tracked()
 local id=tonumber(PDA.Pref and PDA.Pref('jobtrack')) or 0;if id<=0 then return nil end
 for _,j in ipairs(JC.state.jobs or {}) do if j.id==id and (j.st=='invited' or j.st=='offered' or j.st=='active' or j.st=='ready') then return j end end
 return nil
end
-- 1.0.11: or a trader job on a place (PRPGE_TraderPlacesClient): one tracked job at a time
local tracked0=tracked
tracked=function()
 local j=tracked0();if j then return j end
 local PC=PRPGE_TraderPlacesClient;local m=PC and PC.Job and PC.Job()
 if m then return {trader=true,m=m,id='tr'..tostring(m.mid),kind=m.kind,st='active'} end
 return nil
end
function H.GoalOf(j) if j.trader then return j.m.place.x,j.m.place.y,'trader' end;return JC.Goal(j) end
H.Tracked=tracked
function H.Set(id) if PDA.SetPref then PDA.SetPref('jobtrack',id or 0);if (id or 0)>0 then PDA.SetPref('trtrack',0) end end end
H.SYMBOL={kill='Skull',survive='House',scout='Exclamation',recover='Star',supply='Star',resupply='Tent',bounty='Target',clear='Skull',escort='House',courier='Exclamation',patrol='Skull',giver='Exclamation'}
----------------------------------------------------------------------------
-- The HUD pointer
----------------------------------------------------------------------------
-- Which way the arrow points on screen (a unit vector, screen y down) for a world offset dx, dy (y = south).
--  * the game's isometric view: north-west is up (sx = dx - dy, sy = (dx + dy) / 2);
--  * Viewpoint's first / third person views (only while Viewpoint is active): its camera looks along the survivor's
--    facing, so straight ahead is up and the arrow turns with the survivor. Viewpoint.View.next() names the NEXT view
--    of its cycle isometric -> first -> third, so 'first' means the isometric view is on now. Asked every 0.25 s.
H.view={at=-1e9,on=false}
function H.Viewpoint3D()
 local now=getTimestampMs and getTimestampMs() or 0
 if now-H.view.at<250 and now>=H.view.at then return H.view.on end
 H.view.at=now;H.view.on=false
 if H.vpOff then return false end
 local okC,C=pcall(require,'PRPGE_Compat');if not (okC and type(C)=='table' and C.Active and C.Active('Viewpoint')) then return false end
 local vp=rawget(_G,'Viewpoint');local V=vp and vp.View;if not (V and V.next) then return false end
 local ok,nx=pcall(V.next)
 if not ok then H.vpOff=true;return false end   -- never asked again this session (no error every frame)
 H.view.on=(nx=='third' or nx=='isometric');return H.view.on
end
function H.Facing(p)
 if not H.noFwd then
  local okF,f=pcall(p.getForwardDirection,p);local ok,fx,fy=okF,nil,nil   -- 1.0.12: every frame while tracked, no new function
  if okF and f then ok,fx=pcall(f.getX,f);if ok then ok,fy=pcall(f.getY,f) end else ok=false end
  if ok and type(fx)=='number' and type(fy)=='number' and (fx~=0 or fy~=0) then return fx,fy end
  if not ok then H.noFwd=true end
 end
 local ok,a=pcall(p.getDirectionAngle,p)
 if ok and type(a)=='number' then local r=math.rad(a);return math.cos(r),math.sin(r) end
 return nil
end
function H.Dir(p,dx,dy)
 local sx,sy
 if H.Viewpoint3D() then
  local fx,fy=H.Facing(p)
  if fx then local l=math.sqrt(fx*fx+fy*fy);fx,fy=fx/l,fy/l
   local ahead=dx*fx+dy*fy;local right=dx*(-fy)+dy*fx   -- the survivor's right is the facing turned a quarter clockwise (seen from above)
   sx,sy=right,-ahead end
 end
 if not sx then sx,sy=dx-dy,(dx+dy)/2 end
 local l=math.sqrt(sx*sx+sy*sy);if l<=.001 then return nil end
 return sx/l,sy/l
end
----------------------------------------------------------------------------
-- The HUD tracker: drawn by the player HUD card at its side, in the same style as the server event tags (XP event,
-- box hunt): beside the card when no event runs, under the event tags when they do, so all of them fit together.
-- The person, the job, the arrow, where to go and how far. Without the card (HUD hidden) a small window of its own
-- in the same look.
----------------------------------------------------------------------------
H.COL={.46,.91,.65};H.LATE={1,.48,.28}
H.cardAt=-1e9
local function ms() return getTimestampMs and getTimestampMs() or 0 end
local function T(k,fb) local TC=PRPGE_TradersClient;if TC and TC.T then return TC.T(k,fb) end;local ok,s=pcall(getText,'UI_PRPGE_'..k);if ok and type(s)=='string' and s~='UI_PRPGE_'..k then return s end;return fb end
local function dist(d) if d<1000 then return tostring(math.floor(d))..' m' end;return string.format('%.1f km',d/1000) end
local function fill(s,v) return Sex.Fill(s,v) end   -- [NAME] and the {N:his|her} forms
-- what the tracker says now, three short lines: {tag = who and the state, title = the one big line, goal = where to go,
-- dist, colour, dx, dy} or nil. Until the job is accepted it names only the person to visit (the job is a secret
-- they tell in person); after that the job, short.
function H.Info(j)
 local p=getSpecificPlayer and getSpecificPlayer(0);if not (p and j) then return nil end
 if j.trader then return H.TrInfo(p,j.m) end   -- 1.0.11
 local x,y,what=JC.Goal(j);if not (x and y) then return nil end
 local ok,px=pcall(p.getX,p);local py;if ok then ok,py=pcall(p.getY,p) end;if not ok then return nil end
 local V=PRPGE_PDAContracts
 local st=V and V.State and V.State(j) or tostring(j.st)
 local g=j.giver or {};local name=tostring(g.name or '?')
 local hidden=(V and V.Hidden and V.Hidden(j)) or (V==nil and j.due==nil)
 local title,where
 if hidden then
  title=fill(j.st=='offered' and T('ALJH_answer','Answer [NAME]') or T('ALJH_visit','Visit [NAME]'),{NAME=name})
  where=(g.fn and g.fn~='' and (tostring(g.fn)..'  -  ') or '')..fill(T('ALJH_near','near [PLACE]'),{PLACE=tostring(g.place or '?')})
 else
  title=V and V.Title and V.Title(j) or tostring(j.kind)
  local w
  if what=='patrol' then w=name..'  -  '..tostring(j.got or 0)..' / '..tostring(j.zn or '?')
  elseif what=='giver' or what=='home' or what=='phome' then w=name..((g.place and g.place~='') and (', '..g.place) or '')
  elseif what=='target' then w=tostring(j.target and j.target.name or (j.target and j.target.fn) or '?')..((j.target and j.target.place and j.target.place~='') and (', '..j.target.place) or '')
  else w=JC.Place and JC.Place(j,'poi') or '' end
  where=fill(T('ALJH_goal_'..tostring(what),tostring(what)),{_N=g.fem,_T=j.target and j.target.fem})..': '..w
 end
 local dx,dy=x-px,y-py;local d=math.sqrt(dx*dx+dy*dy)
 local due=(j.st=='active') and j.due or ((j.st=='invited' or j.st=='offered') and j.inv) or nil
 local late=due and JC.state.now and (tonumber(due) or 0)-(tonumber(JC.state.now) or 0)<12
 local tag=hidden and (T('ALJH_tag','A-LIFE CONTRACT')..'  -  '..st) or (name..'  -  '..st)
 return {tag=tag,title=title,goal=where,dist=dist(d),col=late and H.LATE or H.COL,dx=dx,dy=dy,d=d,p=p}
end
-- 1.0.11: a trader job on a place: her name and TRADER JOB, the job, what and where with the count
function H.TrInfo(p,m)
 local PC=PRPGE_TraderPlacesClient;local TC=PRPGE_TradersClient;local pl=m.place;if not (PC and TC and type(pl)=='table') then return nil end
 local ok,px=pcall(p.getX,p);local py;if ok then ok,py=pcall(p.getY,p) end;if not ok then return nil end
 local dx,dy=pl.x-px,pl.y-py;local d=math.sqrt(dx*dx+dy*dy)
 return {tag=tostring(TC.TraderName(m.tr))..'  -  '..T('TRH_tag','TRADER JOB'),title=TC.MissionTitle(m),goal=PC.HudGoal(m),dist=dist(d),col=H.COL,dx=dx,dy=dy,d=d,p=p}
end
-- a text cut to fit a width (never shrunk below 90 %: the old tracker squeezed long job names until they were unreadable)
local Words=nil
function H.Fit(tm,font,s,room)
 s=tostring(s);local w=tm:MeasureStringX(font,s)
 if w<=room then return s,1 end
 if w*.9<=room then return s,room/w end
 while #s>1 and tm:MeasureStringX(font,s..'...')*.9>room do s=s:sub(1,#s-1);while #s>1 and s:byte(#s)>=128 and s:byte(#s)<192 do s=s:sub(1,#s-1) end end
 s=s..'...';return s,math.min(1,room/math.max(1,tm:MeasureStringX(font,s)))
end
-- the big line on at most two lines (words kept whole; Chinese / Japanese / Korean split by PRPGE_Words)
function H.Lines(tm,font,s,room)
 s=tostring(s);if tm:MeasureStringX(font,s)<=room then return {s} end
 if Words==nil then local ok,W=pcall(require,'PRPGE_Words');Words=ok and type(W)=='table' and W or false end
 if not (Words and Words.Split) then return {(H.Fit(tm,font,s,room))} end
 local ws,js=Words.Split(s);local a,i='',1
 while i<=#ws do local t=a=='' and ws[i] or (a..js[i]);if a~='' and tm:MeasureStringX(font,t)>room then break end;a=t;i=i+1 end
 if i>#ws then return {a} end
 local b='';for k=i,#ws do b=b=='' and ws[k] or (b..js[k]) end
 return {a,(H.Fit(tm,font,b,room))}
end
H.W=330
-- the height the tracker needs at scale s for this text (one or two big lines)
function H.Need(info,s)
 local tm=getTextManager();if not (tm and info) then return math.floor(64*s) end
 local rad=math.floor(46*s/2);local room=math.floor(H.W*s)-(8*s+rad*2+10*s)-12*s
 local n=#H.Lines(tm,UIFont.Medium,info.title,room)
 local bh,sh=tm:MeasureStringY(UIFont.Medium,'A'),tm:MeasureStringY(UIFont.Small,'A')
 return math.floor(sh+bh*n+sh+16*s),n
end
local function rounded(ui,x,y,w,h,r,fill,fa) if Skin and Skin.Rounded then Skin.Rounded(ui,x,y,w,h,r,fill,fa) else ui:drawRect(x,y,w,h,fa,fill[1],fill[2],fill[3]) end end
-- one tracker block at (x, y) of ui, w x h, scale s
function H.Block(ui,x,y,w,h,s,animated,info)
 local tm=getTextManager();if not (tm and info) then return end
 local c=info.col;local t=ms()/1000
 local pulse=animated and .6+.4*math.sin(t*2.2) or .8
 ui:drawRect(x-3,y-3,w+6,h+6,.10*pulse,c[1],c[2],c[3])
 rounded(ui,x,y,w,h,math.floor(8*s),{c[1]*.11,c[2]*.11,c[3]*.11},.94)
 ui:drawRectBorder(x,y,w,h,.55+.45*pulse,c[1],c[2],c[3])
 if animated then local sx=x+8+((t*.30)%1)*(w-24);ui:drawRect(sx,y+3,10*s,h-6,.08,1,1,.95) end
 -- the arrow: a dial with dots growing toward where to go (the game's view, or Viewpoint's first / third person)
 local rad=math.floor(math.min(h-14*s,46*s)/2);local cx,cy=x+8*s+rad,y+h/2
 rounded(ui,cx-rad,cy-rad,rad*2,rad*2,rad,c,.55);rounded(ui,cx-rad+2*s,cy-rad+2*s,rad*2-4*s,rad*2-4*s,rad-2*s,{.01,.04,.03},1)
 local sx,sy=nil,nil;if info.d>.5 then sx,sy=H.Dir(info.p,info.dx,info.dy) end
 if sx then for k=1,6 do local f=k/6;local d=(2+f*6)*s;rounded(ui,cx+sx*rad*.8*f-d/2,cy+sy*rad*.8*f-d/2,d,d,d/2,c,(.35+.65*f)*(animated and (.7+.3*math.sin(t*4)) or 1)) end
 else rounded(ui,cx-5*s,cy-5*s,10*s,10*s,5*s,c,1) end
 local tx=cx+rad+10*s;local room=x+w-12*s-tx
 local big,small=UIFont.Medium,UIFont.Small
 local bh,sh=tm:MeasureStringY(big,'A'),tm:MeasureStringY(small,'A')
 local function put(str,px,ty,font,col,a,rm) local t,sc=H.Fit(tm,font,str,rm or room);ui:drawTextZoomed(t,px,ty,sc,col[1],col[2],col[3],a or 1,font) end
 local lines=H.Lines(tm,big,info.title,room)
 local total=sh+bh*#lines+sh+6*s
 if h<total then lines={(H.Fit(tm,big,info.title,room))};total=sh+bh+sh+6*s end
 if h<total then big=UIFont.Small;bh=sh;lines={(H.Fit(tm,big,info.title,room))};total=sh*3+4*s end
 local y0=y+(h-total)/2
 -- line 1: who / the state (left), how far (right, bright)
 local dw=tm:MeasureStringX(small,info.dist)
 put(info.tag,tx,y0,small,c,.85,room-dw-10*s)
 ui:drawTextZoomed(info.dist,tx+room-dw,y0,1,1,1,1,1,small)
 -- the big line(s): the person to visit, or the job once accepted
 for i,l in ipairs(lines) do put(l,tx,y0+sh+2*s+(i-1)*bh,big,{1,.97,.90}) end
 -- where to go
 put(info.goal,tx,y0+sh+bh*#lines+4*s,small,{.62,.85,1})
end
-- the player card draws it (PRPGE_PlayerCard, after the event tags): ui = the card, ox / oy its shake, h its height
function H.OnCard(ui,animated,ox,oy,h,s)
 local j=tracked();if not j then return end
 local info=H.Info(j);if not info then return end
 H.cardAt=ms()
 local core=getCore();s=s or 1;ox,oy=ox or 0,oy or 0
 local tw=math.floor(H.W*s);local gap=math.floor(7*s);local need=H.Need(info,s)
 local right=ui:getAbsoluteX()+ui.width+gap+tw<=core:getScreenWidth()-4
 local x=right and ui.width+gap+ox or -gap-tw+ox
 local B=PRPGE_XPBoostClient;local events=B and B.Rows and #B.Rows()>0
 local c=info.col
 if events then
  -- under the event tags, joined to them
  local th=B.Height and math.max(h,B.Height(h,s,ui)) or h   -- 1.0.12: under the last tag (the column can be taller than the card)
  local bh=math.max(math.floor(64*s),need);local y=oy+th+6*s
  local lx=right and ui.width+gap+ox+12*s or -gap-12*s+ox
  ui:drawRect(lx,oy+th,3*s,6*s,.75,c[1],c[2],c[3])
  H.Block(ui,x,y,tw,bh,s,animated,info)
 else
  local bh=math.max(math.floor(58*s),h,need)
  local cxp=right and ui.width+ox or x+tw
  ui:drawRect(cxp,oy+bh/2-2*s,gap,4*s,.75,c[1],c[2],c[3])
  H.Block(ui,x,oy,tw,bh,s,animated,info)
 end
end
local Tag=ISUIElement:derive('PRPGE_ALifeJobsTag')
function Tag:new() local o=ISUIElement.new(self,0,0,H.W,74);o.keepOnScreen=false;return o end   -- ISUIElement draws no background of its own
function Tag:prerender() end
function Tag:render()
 local j=tracked();if not j then return end
 local info=H.Info(j);if not info then return end
 local need=H.Need(info,1);if self.height~=need then self:setHeight(need) end
 H.Block(self,0,0,self.width,self.height,1,PDA.Animated and PDA.Animated(),info)
end
-- the small window shows only while the card does not draw the tracker (the HUD card hidden or gone)
function H.Place()
 local t=H.tag;if not t then return end
 local on=tracked()~=nil and ms()-H.cardAt>600
 if on then local x,y=16,getCore():getScreenHeight()-220;if t.x~=x or t.y~=y then t:setX(x);t:setY(y) end end
 if t:isVisible()~=on then t:setVisible(on) end
end
local placedAt=0
-- a new job is followed at once (the newest one the survivor has not seen yet); untracking is kept
H.seen=nil
function H.Auto()
 local jobs=JC.state.jobs or {};if not JC.state.at then return end
 if H.seen==nil then H.seen={};for _,j in ipairs(jobs) do H.seen[j.id]=true end;return end
 for _,j in ipairs(jobs) do
  if not H.seen[j.id] then H.seen[j.id]=true;if j.st=='invited' or j.st=='offered' or j.st=='active' then H.Set(j.id) end end
 end
end
function H.Tick()
 pcall(H.Auto)
 -- made once; if the game refuses it, the pointer stays off (never retried: a failure every tick would flood the log)
 if not H.tag then
  if H.tagFailed then return end
  local ok,err=pcall(function() H.tag=Tag:new();H.tag:initialise();H.tag:instantiate();H.tag:addToUIManager();H.tag:setVisible(false) end)
  if not ok then H.tag=nil;H.tagFailed=true;print('[Survivor PDA] contract pointer off: '..tostring(err));return end
 end
 H.Place()
end
----------------------------------------------------------------------------
-- The world map marker
----------------------------------------------------------------------------
H.marks={}
local function clear(map)
 local api=map and map.mapAPI and map.mapAPI.getSymbolsAPIv2 and map.mapAPI:getSymbolsAPIv2()
 for _,m in ipairs(H.marks) do if api then pcall(function() api:removeSymbol(m.s) end) end end
 H.marks={}
end
function H.Mark(map)
 local j=tracked()
 local x,y,what=nil,nil,nil;if j then x,y,what=H.GoalOf(j) end
 local m=H.marks[1]
 if m and j and m.id==j.id and m.what==what and math.abs(m.x-x)<3 and math.abs(m.y-y)<3 then return end
 clear(map)
 if not (j and x and y) then return end
 local ok=pcall(function()
  local api=map.mapAPI:getSymbolsAPIv2()
  local s=api:addTexture(H.SYMBOL[what=='giver' and 'giver' or j.kind] or 'Exclamation',x,y)
  s:setRGBA(1,.55,.15,1);s:setAnchor(.5,.5);s:setScale(ISMap and ISMap.SCALE or .666)
  H.marks[1]={s=s,id=j.id,what=what,x=x,y=y}
 end)
 if not ok then H.marks={} end
end
if ISWorldMap and not ISWorldMap.prpgeJobs then
 ISWorldMap.prpgeJobs=true
 local render,close=ISWorldMap.render,ISWorldMap.close
 ISWorldMap.render=function(self,...) local r=render(self,...);pcall(H.Mark,self);return r end
 ISWorldMap.close=function(self,...) pcall(clear,self);return close(self,...) end
end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function() require('PRPGE_Tick').Add(function() pcall(H.Tick) end,10,'ALifeJobsHUD') end) end
-- (1.0.12 A-Life reports) when the step's person has no body yet the goal line says what to do: they are on the way
-- (A-Life brings them out of sight), step back (never next to you), or call them on the PDA radio
function H.MeetText(j)
 local mt=type(j)=='table' and j.mt or nil;if type(mt)~='table' or mt.s=='live' or mt.s=='far' or not mt.s then return nil end
 local tgt=j.st=='active' and (j.kind=='courier' or j.kind=='escort' or j.kind=='bounty')
 local who=tgt and j.target or j.giver or {}
 local v={NAME=tostring(who.name or '?'),N=tostring(math.floor((tonumber(mt.k) or 30)+5)),_N=j.giver and j.giver.fem,_T=j.target and j.target.fem}
 if mt.r then return fill(T('ALJR_radio','No sign of [NAME]? Use RADIO on the PDA contract'),v) end
 if mt.s=='close' then return fill(T('ALJR_close','Step back about [N] m - [NAME] never shows up right next to you'),v) end
 return fill(T('ALJR_coming','[NAME] is on the way - people arrive out of sight'),v)
end
do local info0=H.Info
 function H.Info(j)
  local i=info0(j);if not i or type(j)~='table' or j.trader then return i end
  local _,_,what=JC.Goal(j)
  if what=='giver' or what=='target' or what=='patrol' then local s=H.MeetText(j);if s then i.goal=s end end
  return i
 end
end
-- (1.0.12) a defend contract: the wave's kills on the goal line
do local info2=H.Info
 function H.Info(j)
  local i=info2(j)
  if i and type(j)=='table' and j.kind=='defend' and j.st=='active' and type(j.wv)=='table' then
   i.goal=i.goal..'  -  '..fill(T('TRW_wave','Wave: [G] / [K] down'),{G=tostring(j.wv.got or 0),K=tostring(j.wv.need or 0)})
  end
  return i
 end
end
PRPGE_ALifeJobsHUD=H
return H
