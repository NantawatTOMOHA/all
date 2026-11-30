-- v0.10.46: live 3D survivor for the player card and the PDA Dossier.
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
-- Build 42 draws a panel's Lua render() AFTER its children, so a UI3DModel added
-- as a child is painted over by the owner's own backgrounds (that is why the
-- portraits were blank in v0.10.45). The model is therefore its own top-level
-- element, kept just above its owner and placed over the owner's frame every
-- frame. Same vanilla calls as the character screen (outfit first, idle, south,
-- non-isometric) and, like it, the character is re-applied regularly so the
-- portrait shows what the survivor is wearing right now. Presentation only.
local M={}
-- v0.10.48: setCharacter rebuilds the model data (visuals, attachments, model
-- slots). Like the vanilla character screen it is re-applied only when the
-- survivor's look changes (clothing / equip events), plus a slow safety refresh.
local REFRESH=20
M.stamp=0
function M.MarkDirty() M.stamp=M.stamp+1 end
if Events then
 for _,name in ipairs({'OnClothingUpdated','OnEquipPrimary','OnEquipSecondary','OnCreatePlayer'}) do
  if Events[name] and Events[name].Add then Events[name].Add(M.MarkDirty) end
 end
end
-- Facing order for a full turn (45 degrees per step; the engine eases between them).
local TURN={'S','SW','W','NW','N','NE','E','SE'}
function M.Rotate(m,step)
 if not m or not IsoDirections then return end
 m._turn=PRPGE_Wrap((m._turn or 1)+(step or 1),#TURN)
 local d=IsoDirections[TURN[m._turn]]
 if d then pcall(function() m:setDirection(d) end) end
end
local STALE=.25   -- hidden when the owner has not placed it for this long
local function now() return (getTimestampMs and getTimestampMs() or 0)/1000 end
local function player() return getSpecificPlayer and getSpecificPlayer(0) end
local function forward(m,name,...)
 local o=m._owner;if not o or not o[name] then return false end
 local x,y=getMouseX()-o:getAbsoluteX(),getMouseY()-o:getAbsoluteY()
 local ok,v=pcall(o[name],o,x,y,...);return ok and v or false
end
-- opts: zoom, yOffset (camera framing), direction.
function M.New(opts)
 if not ISUI3DModel then return nil end
 opts=opts or {}
 local ok,m=pcall(function()
  local m=ISUI3DModel:new(0,0,10,10);m:initialise()
  m.keepOnScreen=false;m.moveWithMouse=false
  m:addToUIManager()
  -- Vanilla order: an outfit gives the model its ModelInstance before any
  -- render (an empty one throws a Java NPE every frame); hidden until the
  -- real character is applied.
  m:setVisible(false)
  if m.setOutfitName then m:setOutfitName('Foreman',false,false) end
  m:setState('idle');m:setIsometric(false)
  if IsoDirections then m:setDirection(opts.direction or IsoDirections.S) end
  if opts.zoom and m.setZoom then m:setZoom(opts.zoom) end
  if opts.yOffset and m.setYOffset then m:setYOffset(opts.yOffset) end
  -- v0.10.58: opts.ext = vanilla random idle animations (a living trader portrait).
  if m.setDoRandomExtAnimations then m:setDoRandomExtAnimations(opts.ext==true) end
  if m.setAnimateWhilePaused then m:setAnimateWhilePaused(true) end
  if m.javaObject and m.javaObject.setConsumeMouseEvents then m.javaObject:setConsumeMouseEvents(false) end
  -- Clicks belong to the owner (card click, PDA), never to model rotation.
  m.onMouseDown=function(self,...) return forward(self,'onMouseDown') end
  m.onMouseUp=function(self,...) return forward(self,'onMouseUp') end
  m.onRightMouseDown=function(self,...) return forward(self,'onRightMouseDown') end
  m.onRightMouseUp=function(self,...) return forward(self,'onRightMouseUp') end
  m.onMouseMove=function() return false end;m.onMouseMoveOutside=function() return false end
  m.onMouseUpOutside=function() return false end
  if opts.rotate then
   local function drag(self,dx)
    if not self._dragging then return false end
    self._drag=(self._drag or 0)+(dx or 0)
    while math.abs(self._drag)>=28 do local s=self._drag<0 and -1 or 1;M.Rotate(self,s);self._drag=self._drag-28*s end
    return true
   end
   local function stop(self)
    self._dragging=false;self._drag=0
    if self.setCapture then self:setCapture(false) end
    -- Give the mouse back to the PDA (it keeps it while open).
    local o=self._owner;if o and o._pda and o.setCapture then o:setCapture(true) end
    return true
   end
   m.onMouseDown=function(self) self._dragging=true;self._drag=0;if self.setCapture then self:setCapture(true) end;return true end
   m.onMouseMove=function(self,dx) return drag(self,dx) end
   m.onMouseMoveOutside=function(self,dx) return drag(self,dx) end
   m.onMouseUp=stop;m.onMouseUpOutside=stop
  end
  m.onMouseWheel=function(self,d) local o=self._owner;if o and o.onMouseWheel then return o:onMouseWheel(d) end;return false end
  local pre=m.prerender
  m.prerender=function(self,...)
   -- The owner stopped drawing it (closed, other tab, HUD off): hide at once.
   if now()-(self._placedAt or -100)>STALE then self:setVisible(false);return end
   if pre then return pre(self,...) end
  end
  return m
 end)
 return ok and m or nil
end
-- Place over (x,y,w,h) in owner coordinates. Call from the owner's render.
function M.Place(m,owner,x,y,w,h,alpha)
 if not m or not owner then return end
 local t=now();m._owner=owner;m._placedAt=t
 local ax,ay=owner:getAbsoluteX()+x,owner:getAbsoluteY()+y
 -- Size before position (vanilla setX/setY clamp with the current size).
 if m.width~=w or m.height~=h then m:setWidth(w);m:setHeight(h) end
 if m.x~=ax or m.y~=ay then m:setX(ax);m:setY(ay) end
 local p=player()
 -- 1.0.8: look changes rebuild the model at most twice in 3 s (the game sends clothing updates often: it rebuilt on
 -- every one); a failed rebuild waits 2 s (it was retried, and logged, every frame)
 local due=p~=nil and t>=(m._retryAt or 0) and (m.character~=p or m._stamp~=M.stamp or t-(m._appliedAt or -100)>=REFRESH)
 if due and m.character==p then if t-(m._winAt or -100)>=3 then m._winAt=t;m._winN=0 end;due=(m._winN or 0)<2 end
 if due then
  m._winN=(m._winN or 0)+1
  local ok=pcall(function() m:setCharacter(p) end)
  if ok then
   if m.character~=p then m.readyAt=t+.2 end
   m.character=p;m._appliedAt=t;m._stamp=M.stamp;m._retryAt=nil
  else m._retryAt=t+2 end
 end
 local show=m.character~=nil and t>=(m.readyAt or 0) and (alpha==nil or alpha>.05)
 if show~=m:isVisible() then m:setVisible(show) end
 -- Stay just above the owner (pushToTop is deferred by the engine, safe here).
 if show and UIManager and UIManager.getUI and m.javaObject and owner.javaObject then
  local ok,list=pcall(UIManager.getUI)
  if ok and list and list.indexOf then
   local mi,oi=list:indexOf(m.javaObject),list:indexOf(owner.javaObject)
   if mi>=0 and oi>=0 and mi<oi and m.bringToTop then m:bringToTop() end
  end
 end
end
-- v0.10.54: place a model for another survivor. who.char = their character
-- (online and loaded on this client), else who.desc = a SurvivorDesc rebuilt from
-- the look the server saved. who.glitch draws the "offline" interference on the
-- model itself (the model is above the PDA, so the PDA cannot draw over it).
function M.PlaceFor(m,owner,x,y,w,h,who)
 if not m or not owner then return false end
 who=who or {}
 local t=now();local before=m._placedAt;m._owner=owner;m._placedAt=t;m._glitch=who.glitch;m._glitchText=who.glitchText
 -- v0.10.100: a camera link (traders) connects for a moment each time it comes back on screen
 -- v0.10.101: the camera link opened at who.connect (the Traders tab); the model shows at once, under it
 m._connectAt=type(who.connect)=='number' and who.connect or nil;m._connectText=who.connectText
 local ax,ay=owner:getAbsoluteX()+x,owner:getAbsoluteY()+y
 if m.width~=w or m.height~=h then m:setWidth(w);m:setHeight(h) end
 if m.x~=ax or m.y~=ay then m:setX(ax);m:setY(ay) end
 if who.char then
  if t>=(m._retryAt or 0) and (m.character~=who.char or t-(m._appliedAt or -100)>=REFRESH) then
   local ok=pcall(function() m:setCharacter(who.char) end)
   if ok then
    if m.character~=who.char then m.readyAt=t+.2 end
    m.character=who.char;m._desc=nil;m._appliedAt=t;m._retryAt=nil
   else m._retryAt=t+2 end   -- 1.0.8: a failure waits 2 s
  end
 elseif who.desc then
  if m._desc~=who.desc then
   local ok=pcall(function() m:setSurvivorDesc(who.desc) end)
   if ok then m._desc=who.desc;m.character=nil;m.readyAt=t+.2 end
  end
 else
  m.character=nil;m._desc=nil
 end
 local show=(m.character~=nil or m._desc~=nil) and t>=(m.readyAt or 0)
 if show~=m:isVisible() then m:setVisible(show) end
 if show and UIManager and UIManager.getUI and m.javaObject and owner.javaObject then
  local ok,list=pcall(UIManager.getUI)
  if ok and list and list.indexOf then
   local mi,oi=list:indexOf(m.javaObject),list:indexOf(owner.javaObject)
   if mi>=0 and oi>=0 and mi<oi and m.bringToTop then m:bringToTop() end
  end
 end
 if not m._glitchHooked then
  m._glitchHooked=true
  local base=m.render
  m.render=function(self,...)
   if base then base(self,...) end
   if self._glitch then M.DrawGlitch(self,self._glitchText) end
   if self._connectAt then local k=1-(now()-self._connectAt)/M.CONNECT_FADE;if k>0 then M.DrawConnect(self,k,self._connectText) end end
  end
 end
 return show
end
-- v0.10.101: a camera feed settling over the live model: a green camera filter, scanlines, noise, tearing
-- bands, a rolling bar and flicker, all fading out over CONNECT_FADE seconds (k: 1 -> 0); the label while
-- the signal is still rough.
M.CONNECT_FADE=1.6
function M.DrawConnect(e,k,label)
 local t=now();local w,h=e.width,e.height;local f=math.floor(t*24)
 e:drawRect(0,0,w,h,.45*k+.08,.04,.30,.12)
 for y=0,h-1,3 do e:drawRect(0,y,w,1,.32*k,0,0,0) end
 for i=1,math.floor(70*k) do
  local s=(i*7919+f*104729)%100003;local x=(s%997)/997*w;local y=((s*31)%991)/991*h
  e:drawRect(x,y,4+(s%3)*4,2,(.10+.25*((s%13)/13))*k,.55,1,.65)
 end
 for i=0,3 do
  local y=((f*37+i*53)%97)/97*h;local sh=(i%2==0 and 1 or -1)*((f+i)%5)*3*k
  e:drawRect(math.max(0,sh),y,w-math.abs(sh),2+(i%3)*3,(.18+.22*(i%2))*k,.35,.95,.55)
 end
 e:drawRect(0,(t*.7%1)*h,w,h*.08,.12*k,.6,1,.7)
 if f%11==0 then e:drawRect(0,0,w,h,.16*k,.7,1,.75) end
 if label and label~='' and k>.35 then
  local tmr=getTextManager();local tw=tmr:MeasureStringX(UIFont.Small,label);local th=tmr:MeasureStringY(UIFont.Small,'Ag')
  local sc=tw>w-8 and (w-8)/tw or 1;local y=h-th*sc-10
  e:drawRect(0,y-4,w,th*sc+8,.55*k,.01,.08,.03)
  e:drawTextZoomed(label,(w-tw*sc)/2,y,sc,.55,1,.65,math.min(1,k*1.6),UIFont.Small)
 end
end
-- Offline look: dark veil, moving interference bars and the label.
function M.DrawGlitch(e,label)
 local t=now();local w,h=e.width,e.height
 e:drawRect(0,0,w,h,.45,0,0,0)
 for i=0,5 do
  local k=math.floor(t*9+i*37)%97/97
  local y=(k*h+i*h/6)%h
  e:drawRect(0,y,w,1+(i%3),.30+.15*(i%2),.85,.20,.18)
 end
 local shift=(math.floor(t*12)%7==0) and 4 or 0
 e:drawRect(shift,h*.62,w-shift,2,.55,.95,.30,.25)
 if label and label~='' then
  local tmr=getTextManager();local tw=tmr:MeasureStringX(UIFont.Small,label)
  local sc=tw>w-6 and (w-6)/tw or 1
  e:drawRect(0,h-tmr:MeasureStringY(UIFont.Small,'Ag')*sc-8,w,tmr:MeasureStringY(UIFont.Small,'Ag')*sc+8,.75,.10,.02,.02)
  e:drawTextZoomed(label,(w-tw*sc)/2,h-tmr:MeasureStringY(UIFont.Small,'Ag')*sc-4,sc,1,.36,.30,1,UIFont.Small)
 end
end
-- v0.10.102: the trader camera link. Build 42 paints the 3D model after the model element's own Lua drawing,
-- so the feed is drawn by a separate top-level element kept just above the model; it lets every click through
-- (the model still turns by dragging). k: 1 = no picture yet, 0 = clear.
M.LINK_DARK=.3;M.LINK=1.1;M.GLITCH_EVERY=9;M.GLITCH_LEN=.16   -- v0.10.103 / v0.10.107: a quick connect, a short glitch reveal, brief interference
-- v0.10.103: small integers only (the clock is in epoch seconds): a repeatable 0..1 per frame or cycle
local function hash(n) n=math.floor(n)%65521;n=(n*7919+104729)%65521;n=(n*7919+12345)%65521;return n/65521 end
M.Hash=hash
-- the n-th interference starts at a random moment inside its 8 s period: 1 at its start, fading
function M.GlitchAt(t)
 local n=math.floor(t/M.GLITCH_EVERY);local s=n*M.GLITCH_EVERY+.5+hash(n+7)*(M.GLITCH_EVERY-M.GLITCH_LEN-1)
 local d=t-s;if d>=0 and d<M.GLITCH_LEN then return 1-.5*d/M.GLITCH_LEN end
 return 0
end
local link
function M.LinkOverlay()
 if link~=nil then return link or nil end
 link=false
 if not (ISUIElement and ISUIElement.new) then return nil end
 local ok,o=pcall(function()
  local o=ISUIElement:new(0,0,8,8);o:initialise();o:instantiate();o.keepOnScreen=false
  o.javaObject:setConsumeMouseEvents(false)
  o.prerender=function(self) if now()-(self._placedAt or -100)>STALE then self:setVisible(false) end end
  o.render=function(self) if self._link then M.DrawLink(self,self._link) end end
  o:addToUIManager();o:setVisible(false)
  return o
 end)
 if ok and o then link=o end
 return link or nil
end
function M.PlaceLink(m,owner,x,y,w,h,info)
 local o=M.LinkOverlay();if not o or not owner then return false end
 o._placedAt=now();o._link=info
 local ax,ay=owner:getAbsoluteX()+x,owner:getAbsoluteY()+y
 if o.width~=w or o.height~=h then o:setWidth(w);o:setHeight(h) end
 if o.x~=ax or o.y~=ay then o:setX(ax);o:setY(ay) end
 if not o:isVisible() then o:setVisible(true) end
 if UIManager and UIManager.getUI and o.javaObject then
  local ok,list=pcall(UIManager.getUI)
  if ok and list and list.indexOf then
   local oi=list:indexOf(o.javaObject)
   local mi=m and m.javaObject and list:indexOf(m.javaObject) or -1
   local pi=owner.javaObject and list:indexOf(owner.javaObject) or -1
   if oi>=0 and (oi<mi or oi<pi) then o:bringToTop() end
  end
 end
 return true
end
function M.LinkLevel(age,t)
 local k=age<M.LINK_DARK and 1 or math.max(0,1-(age-M.LINK_DARK)/(M.LINK-M.LINK_DARK))
 local g=k
 if k<=0 then local i=M.GlitchAt(t);if i>0 then g=.6*i end end   -- v0.10.103: an interference now and then
 return k,g
end
-- v0.10.103: the picture jumps a few pixels while the signal is unstable (reveal, interference); 0,0 otherwise
function M.LinkShake(age,t)
 local k,g=M.LinkLevel(age,t)
 if age<M.LINK_DARK or g<=0 then return 0,0 end
 local f=math.floor(t*30);local a=k>0 and (1+5*k) or (2+5*g)
 return math.floor((hash(f)-.5)*2*a+.5),math.floor((hash(f+101)-.5)*a+.5)
end
-- v0.10.103: while the trader comes in, whole frames drop out (alpha of the dark frame, 0 = picture)
function M.LinkDrop(age,t)
 local k,g=M.LinkLevel(age,t)
 if age<M.LINK_DARK or g<=0 then return 0 end
 local f=math.floor(t*28)   -- v0.10.107: faster flicker
 if k>0 then return hash(f+33)<.15+.55*k and (.55+.40*k) or 0 end
 return hash(f+57)<.35 and .55 or 0
end
function M.DrawLink(e,info)
 local t=now();local age=t-(info.at or t);local w,h=e.width,e.height;local f=math.floor(t*24)
 local k,g=M.LinkLevel(age,t)
 -- no picture yet: the feed is dark
 if age<M.LINK_DARK then e:drawRect(0,0,w,h,.90,.01,.05,.03) end
 -- the digital camera feed, always: green grade, scanlines, a slow rolling bar
 e:drawRect(0,0,w,h,.08+.30*k,.10,.45,.22)
 for y=0,h-1,3 do e:drawRect(0,y,w,1,.10+.25*k,0,0,0) end
 e:drawRect(0,(t*.35%1)*h,w,math.max(6,h*.06),.05+.10*k,.6,1,.7)
 -- v0.10.103: unstable signal: frames drop out and bright tearing bands cross the picture
 local drop=M.LinkDrop(age,t)
 if drop>0 then e:drawRect(0,0,w,h,drop,.01,.05,.03) end
 if g>0 and age>=M.LINK_DARK then
  for i=0,2 do
   local s=hash(f*3+i);local bh=math.max(3,math.floor(h*(.02+.05*hash(f+i+9))))
   e:drawRect(0,s*(h-bh),w,bh,(.25+.30*g),.30+.5*hash(f+i),.95,.55+.3*hash(f+i+4))
  end
 end
 if g>0 then
  for i=1,math.floor(90*g) do
   local s=(i*7919+f*104729)%100003;local x=(s%997)/997*w;local y=((s*31)%991)/991*h
   e:drawRect(x,y,4+(s%3)*5,2,(.12+.30*((s%13)/13))*g,.55,1,.65)
  end
  for i=0,4 do
   local y=((f*37+i*53)%97)/97*h;local sh=(i%2==0 and 1 or -1)*((f+i)%5)*4*g
   e:drawRect(math.max(0,sh),y,w-math.abs(sh),2+(i%3)*4,(.20+.25*(i%2))*g,.35,.95,.55)
  end
  if f%9==0 then e:drawRect(0,0,w,h,.20*g,.7,1,.75) end
 end
 -- the corner dot of a live feed
 e:drawRect(8,8,7,7,(math.floor(t*1.5)%2==0) and .9 or .25,.95,.30,.25)
 -- connecting: the trader's name and the signal climbing
 if info.label and k>.30 then
  local tmr=getTextManager();local sc=info.scale or 1;local a=math.min(1,(k-.30)*2.5)
  local tw=tmr:MeasureStringX(UIFont.Small,info.label)*sc;local th=tmr:MeasureStringY(UIFont.Small,'Ag')*sc
  if tw>w-12 then sc=sc*(w-12)/tw;tw=w-12 end
  local cy=h/2-th
  e:drawRect(0,cy-6,w,th+12,.55*a,.01,.06,.03)
  e:drawTextZoomed(info.label,(w-tw)/2,cy,sc,.55,1,.65,a,UIFont.Small)
  local n=(math.floor(t*3)%4)+1;local bx=w/2-22;local by=cy+th+30
  for i=1,4 do local hh=4+i*4;e:drawRect(bx+(i-1)*11,by-hh,8,hh,(i<=n and .9 or .25)*a,.40,.92,.55) end
 end
end
function M.Hide(m) if m and m:isVisible() then m:setVisible(false) end end
function M.Destroy(m)
 if not m then return end
 m:setVisible(false);m._owner=nil
 if m.removeFromUIManager then pcall(function() m:removeFromUIManager() end) end
end
return M
