-- Client-only presentation and eligibility. Never changes game speed or equipment.
-- v0.10.41: draggable, resizable rugged PDA with a living phosphor screen.
-- v0.10.48: more settings, use while running, plate linked to SURVIVOR.NET.
-- v0.10.47: walk with the PDA, claim scene, faster transitions, box auto-open.
-- v0.10.46: danger-coloured theme; RPG windows open as PDA pages with BACK.
-- v0.10.42: bezel drag, exact saved layout, PDA sounds, device pose with a 3D
-- hand-held PDA, touch ripples, hover reticle, boot text and a status ticker.
local D={}
local Skin=require 'PRPGE_Skin'
local Audio=require 'RPG_Client_ModAudio'
local path='media/ui/RPGSkillTreeExpanded/'
local tex={scan=getTexture(path..'PRPGE_PDA_Scan.png'),vignette=getTexture(path..'PRPGE_PDA_Vignette.png'),
 band=getTexture(path..'PRPGE_PDA_Band.png'),ring=getTexture(path..'PRPGE_PDA_Ring.png'),glow=getTexture(path..'PRPGE_PDA_Glow.png'),
 noise={getTexture(path..'PRPGE_PDA_Noise1.png'),getTexture(path..'PRPGE_PDA_Noise2.png'),getTexture(path..'PRPGE_PDA_Noise3.png')}}
-- Phosphor palette used by the tree while it is shown on the PDA screen.
D.P={screen={.010,.030,.021},well={.006,.020,.014},panel={.014,.046,.032},edge={.17,.50,.34},
 row={.018,.062,.042},rowHeader={.030,.092,.062},button={.026,.078,.052},buttonHover={.052,.150,.098},
 text={.84,.95,.87},muted={.50,.66,.57},accent={.62,.97,.75},phosphor={.36,.92,.60},
 chassis={.118,.126,.104},chassisLight={.180,.190,.160},chassisDark={.062,.066,.056},rubber={.036,.039,.035}}
local P=D.P
D.POSE={READ=1,DEVICE=2,MAP=3}
D.SOUNDS={ALL=1,ESSENTIAL=2,OFF=3}
local options={}
local function optionLabel(key,fallback)
 local ok,s=pcall(getText,key);if ok and type(s)=='string' and s~=key and s~='' then return s end;return fallback
end
local function registerOptions()
 if not PZAPI or not PZAPI.ModOptions then pcall(require,'PZAPI/ModOptions') end
 local api=PZAPI and PZAPI.ModOptions;if not api or not api.create then return end
 local page=api.getOptions and api:getOptions('ProjectRPGExpanded') or nil
 if not page then page=api:create('ProjectRPGExpanded','PDA') end
 page.name=optionLabel('UI_PRPGE_ModOptionsTitle','Survivor PDA')
 -- v0.10.51: the pose follows the use of the PDA (no option).
 for _,o in ipairs({{'PDASounds',{'All','Essential','Off'}}}) do
  local opt=page.getOption and page:getOption(o[1]) or nil
  if not opt then
   opt=page:addComboBox(o[1],optionLabel('UI_PRPGE_'..o[1],o[1]),optionLabel('UI_PRPGE_'..o[1]..'_Tooltip',''))
   for i,v in ipairs(o[2]) do opt:addItem('UI_PRPGE_'..o[1]..'_'..v,i==1) end
  end
  options[o[1]]=opt
 end
end
pcall(registerOptions)
function D.Option(name)
 local opt=options[name];local n=1
 if opt and opt.getValue then local ok,v=pcall(function() return opt:getValue() end);if ok then n=math.floor(tonumber(v) or 1) end end
 return n
end
-- Sound names; essential ones still play with 'essential only'.
local ESSENTIAL={Open=true,Close=true,Key=true,Deny=true,HudSP=true,HudDanger=true,MailIn=true,BatteryDead=true,MissionDone=true,MailSent=true,ContactRequest=true,ContactAdded=true,TraderOpen=true,XPEvent=true}   -- v0.10.78: TraderOpen
local lastSound={}
function D.Sound(name)
 local mode=D.Option('PDASounds')
 if mode==D.SOUNDS.OFF or mode==D.SOUNDS.ESSENTIAL and not ESSENTIAL[name] then return false end
 local at=(getTimestampMs and getTimestampMs() or 0)
 -- Light rate limit so fast hovering or dragging never machine-guns the mixer.
 if lastSound[name] and at-lastSound[name]<(name=='Hover' and 45 or 25) then return false end
 lastSound[name]=at
 return Audio.play('PRPGE_PDA_'..name)
end
-- Bezel thickness around the screen (drawn outside the element's bounds).
D.BEZEL={side=16,top=30,bottom=32}
D.HEADER=64
-- Current PDA tab: Home is the first page (kept while the game runs).
D.Tab='home'
D.LEVELS=6
local function now()
 return (getTimestampMs and getTimestampMs() or getTimeInMillis and getTimeInMillis() or 0)/1000
end
local function clamp(n,a,b) return math.max(a,math.min(b,n)) end
local function inside(x,y,r) return r and x>=r.x and y>=r.y and x<r.x+r.w and y<r.y+r.h end
local function visible(o) return o and o.isVisible and o:isVisible() end
----------------------------------------------------------------------------
-- v0.10.46: the PDA takes the colour of the world danger. Stage 1 (calm) is the
-- original phosphor green; each stage turns the whole screen palette (and the
-- shared RPG window palette) towards the stage colour, red at the top or
-- during a horde. A hue rotation keeps every brightness and contrast as it is;
-- class, rarity and status colours are never touched.
----------------------------------------------------------------------------
local THEMED={'screen','well','panel','edge','row','rowHeader','button','buttonHover','text','muted','accent','phosphor'}
local follow={{P,THEMED}}
D.THEME_STAGES={{.36,.92,.60},{.83,.78,.34},{1,.65,.25},{.98,.37,.26},{.95,.24,.36}}
D.THEME_HORDE={.98,.30,.23}
local function hsv(r,g,b)
 local mx,mn=math.max(r,g,b),math.min(r,g,b);local d=mx-mn;local h=0
 if d>0 then
  if mx==r then h=((g-b)/d)%6 elseif mx==g then h=(b-r)/d+2 else h=(r-g)/d+4 end
  h=h*60
 end
 return h,mx>0 and d/mx or 0,mx
end
local function rgb(h,s,v)
 h=(h%360)/60;local i=math.floor(h);local f=h-i
 local p,q,t=v*(1-s),v*(1-s*f),v*(1-s*(1-f))
 if i==0 then return v,t,p elseif i==1 then return q,v,p elseif i==2 then return p,v,t
 elseif i==3 then return p,q,v elseif i==4 then return t,p,v end
 return v,p,q
end
local CALM_HUE=hsv(P.phosphor[1],P.phosphor[2],P.phosphor[3])
local shift,targetShift,lastTick,lastTarget=0,0,nil,-100
D._themeBase={}
local function snapshot(tbl,keys)
 local base={};for _,k in ipairs(keys) do local c=tbl[k];if c then base[k]={c[1],c[2],c[3]} end end
 return base
end
D._themeBase[1]=snapshot(P,THEMED)
-- Other palettes (the shared RPG window skin) follow the same shift.
function D.ThemeFollow(tbl,keys)
 for _,f in ipairs(follow) do if f[1]==tbl then return end end
 follow[#follow+1]={tbl,keys};D._themeBase[#follow]=snapshot(tbl,keys)
end
function D.ThemeShift() return shift end
function D.Recolor(r,g,b)
 if shift==0 then return r,g,b end
 local h,s,v=hsv(r,g,b);return rgb(h+shift,s,v)
end
-- Danger colour now (calm green when world danger is off or unavailable).
function D.ThemeTarget()
 if D.Pref and D.Pref('theme')==2 then return D.THEME_STAGES[1],1 end
 local ok,M=pcall(require,'PRPGE_StandaloneHUD')
 local d=ok and type(M)=='table' and M.DangerStatus and select(2,pcall(M.DangerStatus))
 if type(d)~='table' or not d.enabled then return D.THEME_STAGES[1],1 end
 if d.phase=='active' then return D.THEME_HORDE,6 end
 local stage=math.max(1,math.min(5,math.floor(tonumber(d.stage) or 1)))
 return D.THEME_STAGES[stage],stage
end
function D.ThemeColor() return {P.phosphor[1],P.phosphor[2],P.phosphor[3]} end
local function apply()
 for i,f in ipairs(follow) do
  local base=D._themeBase[i]
  for k,c in pairs(base) do
   local out=f[1][k]
   if out then out[1],out[2],out[3]=D.Recolor(c[1],c[2],c[3]) end
  end
 end
 Skin.HueShift=shift
end
-- Smoothly follows the danger stage (about two seconds per change).
function D.ThemeTick(force)
 local t=now()
 if force or t-lastTarget>=1 then
  lastTarget=t
  local c,stage=D.ThemeTarget()
  if stage==1 then targetShift=0 else
   local d=(hsv(c[1],c[2],c[3])-CALM_HUE)%360;if d>180 then d=d-360 end;targetShift=d
  end
  D._themeStage=stage
 end
 local dt=lastTick and clamp(t-lastTick,0,.5) or 1;lastTick=t
 local old=shift
 if force then shift=targetShift else
  local step=dt*120;local diff=targetShift-shift
  shift=math.abs(diff)<=step and targetShift or shift+(diff>0 and step or -step)
 end
 if shift~=old or force then apply() end
 return shift
end
local aimKey,aimKeyAt=nil,-100
function D.AimHeld(p)
 local pad=false;pcall(function() pad=p:getJoypadBind()>=0 end)
 if pad then return true end
 if isMouseButtonDown and isMouseButtonDown(1) then return true end
 local t=now();if t-aimKeyAt>=1 then aimKeyAt=t;aimKey=nil;pcall(function() aimKey=getCore():getKey('Aim') end) end
 return aimKey~=nil and aimKey>0 and isKeyDown~=nil and isKeyDown(aimKey)==true
end
-- 1.0.9 (player reports, Viewpoint, single player too): only real reasons keep the PDA closed. D.KeepOpen = what may
-- close an open PDA (checked every frame): the local player, alive and awake, in the world, a working PDA, not aiming.
-- D.CanUse = opening: the same, and not while the game's own menu (Escape) or Options is really on screen. Never the
-- game speed or a pause (no reason to block a menu-style device), never the Options screen's leftover confirm dialog
-- (MainOptions.instance.modal stays set after it closed: 'options open' for the rest of the game).
local function onScreen(o)
 if not o or not o.isVisible then return false end
 local ok,v=pcall(function() if o.isReallyVisible then return o:isReallyVisible() end;return o:isVisible() end)
 return ok and v==true
end
D.OnScreen=onScreen
function D.KeepOpen(p)
 D.why=nil
 if not p or not getSpecificPlayer or p~=getSpecificPlayer(0) then D.why='not the local player';return false end
 -- v0.10.55: immersive mode needs a Survivor PDA in the inventory.
 if PRPGE_PDAMode and not PRPGE_PDAMode.Available(p) then D.why='no working Survivor PDA';return false end
 if not getCell or not getCell() or not p.getCurrentSquare or not p:getCurrentSquare() then D.why='not in the world';return false end
 if p.isDead and p:isDead() or p.isAsleep and p:isAsleep() then D.why='dead or asleep';return false end
 -- walking, running and sprinting are allowed; really aiming (the aim button held) puts the PDA away
 if p.isAiming and p:isAiming() and D.AimHeld(p) then D.why='aiming';return false end
 return true
end
function D.CanUse(p)
 if not D.KeepOpen(p) then return false end
 if D.Paused() then D.why='game paused';return false end   -- 1.0.11 (user): not while the game is paused
 local ms=MainScreen and MainScreen.instance
 if ms and (ms.inGame==false or onScreen(ms)) then D.why='main menu';return false end
 if ms and onScreen(ms.mainOptions) then D.why='options open';return false end
 if MainOptions and onScreen(MainOptions.instance) then D.why='options open';return false end
 return true
end
----------------------------------------------------------------------------
-- Per-machine layout preferences (size step and screen-relative centre).
----------------------------------------------------------------------------
D.PREFS_FILE='PRPGE_PDA_Layout.txt'
-- textsize 1-3, starttab 1-3 (0 = last used), theme 1 danger / 2 always green,
-- boot 1/0, portrait 1/0 (HUD 3D head), popups 1/0 (HUD banners/shake), rankrotate 1/0,
-- holditem 1/0 (v0.10.53: the Survivor PDA item in the hand / cosmetic poses).
-- alarm 1/0 (1.0.10: the World Danger alarm sound when the stage rises).
-- tab<id> 1/0 (1.0.10: the player's own PDA tabs; the BANK tab is off until the player switches it on)
D.PREF_DEFAULTS={evtags=1,textsize=2,starttab=1,theme=1,boot=1,portrait=1,popups=1,rankrotate=1,lang=1,holditem=1,alarm=1,
 tabtree=1,tabdanger=1,tabops=1,tabtraders=1,tabcontacts=1,tabbank=0,jobtrack=0}   -- jobtrack: the A-Life contract followed on the HUD
local prefs
local function screen()
 local c=getCore();return c:getScreenWidth(),c:getScreenHeight()
end
local function limits()
 local sw,sh=screen();local b=D.BEZEL
 -- v0.10.78: a little bigger at every step (smallest 1060 x 720, largest up to 1840 x 1120, screen permitting).
 local maxW=math.max(320,math.min(1840,sw-2*b.side-12));local maxH=math.max(240,math.min(1120,sh-b.top-b.bottom-12))
 return math.min(maxW,1060),math.min(maxH,720),maxW,maxH
end
function D.DefaultSize()
 -- The step closest to the previous fixed 1240x780 PDA.
 local minW,_,maxW=limits();local target=math.min(1240,maxW);local best,diff=1,math.huge
 for i=1,D.LEVELS do
  local w=minW+(maxW-minW)*(i-1)/(D.LEVELS-1)
  if math.abs(w-target)<diff then best,diff=i,math.abs(w-target) end
 end
 return (best-1)/(D.LEVELS-1)
end
function D.LoadPrefs()
 if prefs then return prefs end
 prefs={size=D.DefaultSize(),cx=.5,cy=.5}
 local ok=pcall(function()
  local r=getFileReader and getFileReader(D.PREFS_FILE,false)
  if not r then return end
  local line=r:readLine()
  while line do
   local k,v=string.match(line,'^(%a+)=([%d%.%-]+)$');v=tonumber(v)
   if v and v==v and k=='fx' then prefs.fx=clamp(math.floor(v),1,3)
   elseif v and v==v and D.PREF_DEFAULTS[k]~=nil then prefs[k]=math.floor(v)
  elseif v and v==v and (k=='size' or k=='cx' or k=='cy') then prefs[k]=clamp(v,0,1)
   elseif v and v==v and (k=='x' or k=='y' or k=='sw' or k=='sh') then prefs[k]=math.floor(v) end
   line=r:readLine()
  end
  r:close()
 end)
 if not ok then prefs={size=D.DefaultSize(),cx=.5,cy=.5} end
 return prefs
end
function D.SavePrefs()
 local p=D.LoadPrefs()
 pcall(function()
  local w=getFileWriter and getFileWriter(D.PREFS_FILE,true,false)
  if not w then return end
  w:write(string.format('size=%.4f\ncx=%.4f\ncy=%.4f\n',p.size,p.cx,p.cy))
  if p.x and p.y and p.sw and p.sh then w:write(string.format('x=%d\ny=%d\nsw=%d\nsh=%d\n',p.x,p.y,p.sw,p.sh)) end
  w:write(string.format('fx=%d\n',p.fx or 1))
  for k in pairs(D.PREF_DEFAULTS) do if p[k]~=nil then w:write(string.format('%s=%d\n',k,p[k])) end end
  w:close()
 end)
end
function D.ResetPrefs()
 local keep={fx=prefs and prefs.fx}
 for k in pairs(D.PREF_DEFAULTS) do keep[k]=prefs and prefs[k] end
 prefs={size=D.DefaultSize(),cx=.5,cy=.5};for k,v in pairs(keep) do prefs[k]=v end;D.SavePrefs()
end
-- v0.10.48 options (Settings tab). Integers only.
function D.Pref(k)
 local ok,p=pcall(D.LoadPrefs);local v=ok and p and p[k]
 if v==nil then v=D.PREF_DEFAULTS[k] end
 return v
end
function D.SetPref(k,v) local p=D.LoadPrefs();p[k]=math.floor(tonumber(v) or D.PREF_DEFAULTS[k] or 0);D.SavePrefs();return p[k] end
-- 1.0.10: the tabs this player keeps on the tab bar (Dossier and Settings always; the rest by the player's switches)
D.TAB_SWITCHES={'tree','danger','ops','traders','contacts','bank'}
function D.TabShown(id)
 if id=='home' or id=='settings' or id=='screen' then return true end
 local v=D.Pref('tab'..tostring(id));return v==nil or v~=0
end
-- Text size of the PDA pages (Dossier, World danger, Settings, Operations, Contacts).
D.TEXT_SCALES={.9,1,1.15}
function D.TextScale() return D.TEXT_SCALES[D.Pref('textsize')] or 1 end
D.START_TABS={'home','tree','danger'}
-- Visual effects level chosen in the PDA configuration: 1 full, 2 reduced
-- (static images, no flicker/ripples/orbits), 3 off (no animation at all).
D.FX_FULL,D.FX_REDUCED,D.FX_OFF=1,2,3
function D.FX()
 -- Safe before the screen exists (tree constructor runs early).
 local ok,p=pcall(D.LoadPrefs)
 return ok and p and p.fx or 1
end
function D.Animated() return D.FX()<D.FX_OFF end
function D.CycleFX() local p=D.LoadPrefs();p.fx=(p.fx or 1)%3+1;D.SavePrefs();return p.fx end
-- Gestures follow the real mouse every frame: robust to missed Java move/up
-- callbacks and to presses on the rubber frame outside the element's bounds.
-- force=true starts a gesture for a press the element itself received.
function D.Poll(ui,force)
 local a=ui and ui._pda;if not a then return end
 local down=isMouseButtonDown and isMouseButtonDown(0) or force==true
 local mx,my=getMouseX(),getMouseY()
 if a.phase=='ready' and D.Input(ui) then
  if down and (not a.wasDown or force) and not a.drag and not a.resize and not a.pressed and not ui._prestigeOpen and not ui._resetConfirm then
   local lx,ly=mx-ui.x,my-a.y
   local onFrame=inside(lx,ly,D.Device(ui)) and not inside(lx,ly,{x=0,y=0,w=ui.width,h=ui.height})
   if inside(lx,ly,D.Grip(ui)) then a.resize={w=ui.width,h=ui.height,mx=mx,my=my};D.Sound('Grab')
   elseif onFrame or D.DragZone(ui,lx,ly) then a.drag={ox=mx-ui.x,oy=my-a.y};ui.isPanning=false;D.Sound('Grab') end
  end
  if a.drag and down then
   local x,y=D.Clamp(mx-a.drag.ox,my-a.drag.oy,ui.width,ui.height);ui:setX(x);ui:setY(y);a.y=y
  elseif a.resize and down then
   local minW,minH,maxW,maxH=limits()
   local tw=(a.resize.w+mx-a.resize.mx-minW)/math.max(1,maxW-minW)
   local th=(a.resize.h+my-a.resize.my-minH)/math.max(1,maxH-minH)
   local s=clamp(math.max(tw,th),0,1);local w,h=D.SizeFor(s)
   local x,y=D.Clamp(ui.x,a.y,w,h)
   ui:setWidth(w);ui:setHeight(h);ui:setX(x);ui:setY(y);a.y=y;D.LoadPrefs().size=s
  elseif (a.drag or a.resize) and not down then D.EndGesture(ui);a.justSaved=true end
  -- Autosave any other change (keys, screen clamp) at most once a second.
  local key=math.floor(ui.x)..','..math.floor(a.y)..','..string.format('%.3f',D.LoadPrefs().size)
  if a.justSaved then a.justSaved=nil;a.savedKey=key;a.savedAt=now()
  elseif not a.drag and not a.resize and key~=a.savedKey and now()-(a.savedAt or 0)>=1 then
   a.savedKey=key;a.savedAt=now();D.Remember(ui);D.SavePrefs()
  end
 end
 if not force then a.wasDown=down end
end
-- Device outline (screen plus bezel) in the element's local coordinates.
function D.Device(ui) local b=D.BEZEL;return {x=-b.side,y=-b.top,w=ui.width+2*b.side,h=ui.height+b.top+b.bottom} end
function D.SizeFor(t)
 local minW,minH,maxW,maxH=limits();t=clamp(t or 0,0,1)
 return math.floor(minW+(maxW-minW)*t),math.floor(minH+(maxH-minH)*t)
end
-- Keep the whole device, bezel included, on screen.
function D.Clamp(x,y,w,h)
 local sw,sh=screen();local b=D.BEZEL
 return math.floor(clamp(x,b.side,math.max(b.side,sw-w-b.side))),math.floor(clamp(y,b.top,math.max(b.top,sh-h-b.bottom)))
end
function D.Geometry()
 local p=D.LoadPrefs();local sw,sh=screen();local w,h=D.SizeFor(p.size)
 local x,y
 -- Same resolution: restore the exact spot; otherwise keep the relative centre.
 if p.x and p.y and p.sw==sw and p.sh==sh then x,y=p.x,p.y else x,y=p.cx*sw-w/2,p.cy*sh-h/2 end
 x,y=D.Clamp(x,y,w,h)
 return x,y,w,h
end
local function remember(ui)
 local p=D.LoadPrefs();local sw,sh=screen()
 -- While sliding in/out the element is off its resting place: use the target.
 local y=ui._pda and ui._pda.y or ui.y
 p.cx=clamp((ui.x+ui.width/2)/math.max(1,sw),0,1);p.cy=clamp((y+ui.height/2)/math.max(1,sh),0,1)
 p.x,p.y,p.sw,p.sh=math.floor(ui.x),math.floor(y),sw,sh
end
D.Remember=remember
-- Resize around the current centre, then keep it on screen.
function D.Resize(ui,t)
 local p=D.LoadPrefs();p.size=clamp(t,0,1)
 local w,h=D.SizeFor(p.size);local cx,cy=ui.x+ui.width/2,ui.y+ui.height/2
 local x,y=D.Clamp(cx-w/2,cy-h/2,w,h)
 ui:setWidth(w);ui:setHeight(h);ui:setX(x);ui:setY(y)
 if ui._pda then ui._pda.y=y end
 remember(ui)
end
function D.Step(ui,dir)
 local p=D.LoadPrefs();local step=1/(D.LEVELS-1)
 local level=math.floor(p.size/step+.5)+dir
 D.Resize(ui,clamp(level,0,D.LEVELS-1)*step);D.SavePrefs()
 D.Sound(dir>0 and 'Grow' or 'Shrink')
end
----------------------------------------------------------------------------
-- Header hardware keys, drag strip and resize grip.
----------------------------------------------------------------------------
function D.Controls(ui)
 local w=ui.width;local y=22;local size=32;local gap=6
 local right=(ui.closeButton and ui.closeButton.x or w-114)-10
 return {
  {id='reset',x=right-size,y=y,w=size,h=size},
  {id='bigger',x=right-size*2-gap,y=y,w=size,h=size},
  {id='smaller',x=right-size*3-gap*2,y=y,w=size,h=size},
 }
end
function D.Grip(ui) return {x=ui.width-26,y=ui.height-26,w=26,h=26} end
function D.DragZone(ui,x,y)
 if y<0 or y>=D.HEADER or x<0 or x>=ui.width then return false end
 for _,r in ipairs(D.Controls(ui)) do if inside(x,y,r) then return false end end
 for _,r in ipairs(ui._controlRects or {}) do if inside(x,y,r) then return false end end
 for _,r in ipairs(ui._tabRects or {}) do if inside(x,y,r) then return false end end
 return true
end
function D.Input(ui)
 if not ui._pda then return true end
 -- A docked RPG window is in front: the PDA underneath does not take input.
 if D.DockActive and D.DockActive(ui) then return false end
 if D.Paused() then return false end   -- 1.0.11 (user): nothing is done on the PDA while the game is paused
 return ui._pda.phase=='ready' and D.KeepOpen(ui.player)   -- 1.0.9
end
-- 1.0.11 (user): the game paused in single player (the game's own isGamePaused, as its inventory uses it; a
-- multiplayer game never pauses). Only the real pause: never a menu, an options screen or the game speed
function D.Paused()
 if isClient and isClient() then return false end
 if not isGamePaused then return false end
 local ok,v=pcall(isGamePaused);return ok and v==true
end
local function focus(ui)
 local p=ui.player
 if ui.setForceCursorVisible then ui:setForceCursorVisible(true) end
 if ui.setCapture then ui:setCapture(true) end
 if p.isBlockMovement and p.setBlockMovement then
  -- Movement stays free (walk with the PDA); the captured mouse keeps the view still.
  ui._pda.wasBlocked=p:isBlockMovement();ui._pda.ownsBlock=false
 end
end
local function release(ui)
 if ui.setCapture then ui:setCapture(false) end
 if ui.setForceCursorVisible then ui:setForceCursorVisible(false) end
 local a=ui._pda;local p=ui.player
 if a and a.ownsBlock and p and p.setBlockMovement then
  -- The native world map owns its own movement/camera lock if opened meanwhile.
  if not visible(ISWorldMap_instance) then p:setBlockMovement(a.wasBlocked==true) end
  a.ownsBlock=false
 end
end
local function stopAction(ui)
 local a=ui._pdaAction;ui._pdaAction=nil
 if a then
  a.finished=true
  -- Stop only this cosmetic action, never the player's next queued action.
  if ISTimedActionQueue and ISTimedActionQueue.hasAction and ISTimedActionQueue.hasAction(a) then
   if a.action then pcall(a.forceStop,a)
   -- 1.0.4: still waiting in the queue (the PDA closed while being taken out): taken out of the queue, it never starts
   else pcall(function() ISTimedActionQueue.getTimedActionQueue(a.character):removeFromQueue(a) end) end
  end
  -- 1.0.8b: still there (its start failed in the engine, so the stop never came back): out of the queue; at the front
  -- the next action starts (the unequip that puts the PDA away)
  if ISTimedActionQueue and ISTimedActionQueue.hasAction and ISTimedActionQueue.hasAction(a) then
   pcall(function() local q=ISTimedActionQueue.getTimedActionQueue(a.character);if q.queue[1]==a then q:onCompleted(a) else q:removeFromQueue(a) end end)
  end
 end
end
local function held() local ok,H=pcall(require,'PRPGE_PDAHeld');return ok and type(H)=='table' and H or nil end
-- v0.10.55: "You have no PDA" over the survivor (rate-limited) and a deny beep.
local noPDAAt=-100
-- v0.10.56: reason 'none' (no PDA), 'nobattery' or 'empty' (battery used up).
D.NOPDA_TEXT={none={'NoPDAInInventory','You have no PDA in your inventory'},nobattery={'PDANoBattery','Your PDA has no battery'},empty={'PDABatteryEmpty','The PDA battery is empty'}}
function D.NoPDA(p,reason)
 local t=(getTimestampMs and getTimestampMs() or 0)/1000;if t-noPDAAt<1.5 then return end;noPDAAt=t
 D.Sound(reason=='empty' and 'BatteryDead' or 'Deny')
 local m=D.NOPDA_TEXT[reason or 'none'] or D.NOPDA_TEXT.none
 local ok,s=pcall(getText,'UI_PRPGE_'..m[1]);if not ok or type(s)~='string' or s=='UI_PRPGE_'..m[1] then s=m[2] end
 if HaloTextHelper and HaloTextHelper.addTextWithArrow and HaloTextHelper.getColorRed then pcall(HaloTextHelper.addTextWithArrow,p,s,false,HaloTextHelper.getColorRed())
 elseif HaloTextHelper and HaloTextHelper.addText then pcall(HaloTextHelper.addText,p,s)
 elseif p and p.Say then pcall(p.Say,p,s) end
end
require 'PRPGE_PDAMode'
pcall(require,'PRPGE_PDABattery')
D.Held=held
-- v0.10.63: is the survivor walking, running or sprinting? (methods checked once, never per-frame pcalls)
local MOVE={'isPlayerMoving','isRunning','isSprinting'}
function D.Moving(p)
 if not p then return false end
 for _,m in ipairs(MOVE) do if type(p[m])=='function' and p[m](p)==true then return true end end
 return false
end
-- v0.10.68: why the PDA did not open, in console.txt (once per reason every 10 s).
local refusedAt={}
-- 1.0.8: the reason on screen when the PDA does not open (it said nothing but a console line)
D.TELL_TEXT={busy={'PDABusy','Busy - finish what you are doing first'},blocked={'PDACannotUse','You cannot use the PDA right now'}}
local tellAt=-10
function D.Tell(p,kind)
 local t=now();if t-tellAt<1.5 then return end;tellAt=t
 local m=D.TELL_TEXT[kind] or D.TELL_TEXT.blocked
 local ok,s=pcall(getText,'UI_PRPGE_'..m[1]);if not ok or type(s)~='string' or s=='UI_PRPGE_'..m[1] then s=m[2] end
 if HaloTextHelper and HaloTextHelper.addTextWithArrow and HaloTextHelper.getColorRed then pcall(HaloTextHelper.addTextWithArrow,p,s,false,HaloTextHelper.getColorRed())
 elseif HaloTextHelper and HaloTextHelper.addText then pcall(HaloTextHelper.addText,p,s) end
end
-- 1.0.8: an action that makes no progress (left in the queue by another mod) must not lock the PDA forever. The first
-- press remembers the first action and its progress; a press D.STALL s later on the same action, same progress = stuck.
D.STALL=1.5   -- 1.0.9: 3 s was long (a second press 1.5 s later on the same action opens the PDA)
-- 1.0.9: the queue holds only the PDA's own reading action (an earlier PDA that was not closed cleanly)
function D.OwnLeftover(p)
 local ok,v=pcall(function()
  local acts=p:getCharacterActions();if acts:size()~=1 then return false end
  local a=acts:get(0);return a~=nil and (a.Type=='PRPGE_PDAReadAction' or (D.Action and getmetatable(a)==D.Action))
 end)
 return ok and v==true
end
local stall={}
function D.Stalled(p)
 local ok,a=pcall(function() local acts=p:getCharacterActions();return acts:size()>0 and acts:get(0) or nil end)
 if not ok or not a then stall.a=nil;return false end
 local okd,d=pcall(function() return a:getJobDelta() end);d=okd and tonumber(d) or -1
 local t=now()
 if stall.a~=a or stall.d~=d then stall.a,stall.d,stall.at=a,d,t;return false end
 return t-stall.at>=D.STALL
end
function D.Refused(why)
 local t=now();if refusedAt[why] and t-refusedAt[why]<10 then return end;refusedAt[why]=t
 print('[PRPGE] PDA open refused: '..tostring(why))
end
-- 1.0.11: a second press within D.INSIST s stops the action that blocks the PDA; what was queued, for console.txt
D.INSIST=4
D.TELL_TEXT.busyagain={'PDABusyAgain','Busy - press again to stop it and open the PDA'}
D.TELL_TEXT.paused={'PDAPaused','The game is paused'}
do local tell0=D.Tell;function D.Tell(p,kind) if kind=='blocked' and D.why=='game paused' then kind='paused' end;return tell0(p,kind) end end   -- 1.0.11: the reason said
function D.QueueText(p)
 local names={}
 pcall(function() local acts=p:getCharacterActions();for i=0,math.min(4,acts:size()-1) do local a=acts:get(i);local tb=instanceof and instanceof(a,'LuaTimedActionNew') and a:getTable() or nil;names[#names+1]=tostring(type(tb)=='table' and tb.Type or a) end end)
 return #names>0 and table.concat(names,', ') or 'empty'
end
-- 1.0.11: the PDA's text fields give back the keyboard when the PDA closes (a hidden field keeping the focus took every
-- key, the PDA key too, until something else was clicked)
function D.DropFocus()
 for _,m in ipairs({'PRPGE_PDAContacts','PRPGE_PDABank'}) do
  local ok,Mo=pcall(require,m)
  if ok and type(Mo)=='table' and type(Mo.fields)=='table' then for _,e in pairs(Mo.fields) do if type(e)=='table' then if e.unfocus then pcall(e.unfocus,e) end;if e.setVisible then pcall(e.setVisible,e,false) end end end end
 end
end
local function makeAction(ui)
 require 'TimedActions/ISReadWorldMap'
 require 'TimedActions/ISTimedActionQueue'
 if not D.Action then
  local A=ISReadWorldMap:derive('PRPGE_PDAReadAction')
  function A:isValid() return not self.finished and self.ui and self.ui._pda and self.ui._pda.phase~='closing' and D.KeepOpen(self.character) end   -- 1.0.9
  -- v0.10.51: reading pose while idle, "using" pose for a moment after each press.
  function A:pose(kind)
   if self._pose==kind then return end
   self._pose=kind
   -- v0.10.69: the reading pose with the landscape PDA in front, also with the PDA item equipped.
   if kind=='use' then
    -- Hands working the device (vanilla electrical tinkering), PDA in the right hand.
    self:setActionAnim('MakingElectrical')
    self:setOverrideHandModelsString('PRPGE_PDA_Hand',nil)
   else
    -- Vanilla reading pose; the 3D PDA sits where the folded map is (left hand).
    self:setAnimVariable('ReadType','newspaper')
    self:setActionAnim(CharacterActionAnims.Read)
    self:setOverrideHandModelsString(nil,'PRPGE_PDA_Read')
   end
   if D.Broadcast then pcall(D.Broadcast,true,kind) end
  end
  function A:start() if self.finished then return end;self:pose('read') end   -- 1.0.4: never after the PDA closed
  function A:update()
   if self.finished then return end   -- 1.0.4
   local a=self.ui and self.ui._pda
   -- v0.10.63: one pose while the PDA is open, the reading one (it also walks and runs); presses
   -- never change it (the old "using" pose had no walking anim and stopped the survivor).
   self:pose('read')
  end
  function A:stop()
   local ui=self.ui;self.finished=true
   -- Remove just this action; base stop() resets the entire queue.
   if ISTimedActionQueue.hasAction(self) then ISTimedActionQueue.getTimedActionQueue(self.character):onCompleted(self) end
   if ui and ui._pdaAction==self then ui._pdaAction=nil;D.HardClose(ui) end
  end
  function A:perform()
   self.finished=true;ISBaseTimedAction.perform(self)
   if self.ui and self.ui._pdaAction==self then self.ui._pdaAction=nil;D.HardClose(self.ui) end
  end
  function A:new(p,ui)
   local o=ISBaseTimedAction.new(self,p);o.ui=ui;o.maxTime=-1;o.useProgressBar=false;o.forceProgressBar=false
   o.stopOnWalk=false;o.stopOnRun=false;o.stopOnAim=false;o.ignoreHandsWounds=true   -- 1.0.8: real aiming closes it through D.CanUse
   return o
  end
  D.Action=A
 end
 local a=D.Action:new(ui.player,ui);ui._pdaAction=a
 ISTimedActionQueue.add(a)
end
local function endGesture(ui)
 local a=ui._pda
 if a and (a.drag or a.resize) then
  D.Sound(a.resize and (ui.width>=a.resize.w and 'Grow' or 'Shrink') or 'Drop');a.drag=nil;a.resize=nil;remember(ui);D.SavePrefs()
 end
end
D.EndGesture=endGesture
function D.HardClose(ui)
 if not ui or ui._pdaRemoved then return end
 endGesture(ui)
 if D.RestoreScreenSize then D.RestoreScreenSize(ui) end
 if ui._pda and ui._pda.phase~='closing' then remember(ui);D.SavePrefs();D.Broadcast(false) end
 ui._pdaRemoved=true;release(ui);stopAction(ui)
 if PRPGE_PDABattery and PRPGE_PDABattery.Stop then pcall(PRPGE_PDABattery.Stop) end
 local H=held();if H and H.Restore then pcall(H.Restore,ui,ui.player) end
 if D.Undock then D.Undock(ui) end
 if D.close then D.close(ui) end
 pcall(D.DropFocus)   -- 1.0.11
end
-- Survivor PDA 1.0.5: a PDA that stays the open one but can no longer be seen (removed by a close that failed half
-- way, hidden, or not drawn for D.STUCK_S seconds) is cleared, so the PDA key opens it again (player report).
D.STUCK_S=1.5
function D.Stuck(ui)
 if not ui then return nil end
 if ui._pdaRemoved then return 'removed' end
 local okV,vis=pcall(function() return ui:isVisible() end);if okV and vis==false then return 'hidden' end
 local a=ui._pda;if a and a.phase~='opening' and now()-(ui._pdaDrawn or a.time or now())>D.STUCK_S then return 'not drawn' end
 return nil
end
function D.Unstick(ui,why)
 D.Refused('stuck PDA cleared: '..tostring(why))
 if not ui._pdaRemoved then pcall(D.HardClose,ui) end
 local UI=D.UI
 if UI and UI.instance==ui and D.close then pcall(D.close,ui) end
 if UI and UI.instance==ui then pcall(function() ui:setVisible(false);ui:removeFromUIManager() end);UI.instance=nil end
end
function D.Close(ui)
 local why=D.Stuck(ui);if why then D.Unstick(ui,why);return end   -- 1.0.5
 if not ui._pda or not D.KeepOpen(ui.player) then D.HardClose(ui);return end   -- 1.0.9
 if ui._pda.phase=='closing' then return end
 endGesture(ui);D.RestoreScreenSize(ui);remember(ui);D.SavePrefs()
 ui._pda.phase='closing';ui._pda.time=now();ui._pda.from=ui.y
 ui.isPanning=false;ui._pressedControl=nil;stopAction(ui)
 local H=held();if H and H.Restore then pcall(H.Restore,ui,ui.player) end
 D.Sound('Close');D.Broadcast(false)
end
function D.Update(ui)
 local a=ui._pda;if not a or ui._pdaRemoved then return not ui._pdaRemoved end
 -- v0.10.56: the battery drains while the PDA is on (immersive mode).
 if a.phase=='ready' and PRPGE_PDABattery and PRPGE_PDABattery.Tick then PRPGE_PDABattery.Tick(ui.player) end
 if not D.KeepOpen(ui.player) then D.HardClose(ui);return false end   -- 1.0.9: never a menu / pause check that can stick
 local elapsed=math.max(0,now()-a.time)
 if a.phase=='opening' then
  local t=math.min(1,elapsed/.38);local ease=1-(1-t)^3
  ui:setY(a.offY+(a.y-a.offY)*ease)
  if t>=1 then a.phase='ready';ui:setY(a.y);a.bootAt=D.Pref('boot')==0 and now()-10 or now() end
 elseif a.phase=='closing' then
  local t=math.min(1,elapsed/.24)
  ui:setY(a.from+(a.offY-a.from)*t*t)
  if t>=1 then D.HardClose(ui);return false end
 end
 return true
end
----------------------------------------------------------------------------
-- Drawing.
----------------------------------------------------------------------------
local function rounded(ui,x,y,w,h,r,c,a) Skin.Rounded(ui,x,y,w,h,r,c,a) end
-- Tile a texture at 1:1 inside a clipped rectangle, offset for animation.
local function tile(ui,t,x,y,w,h,ox,oy,a,c)
 if not t then return end
 ui:setStencilRect(x,y,w,h)
 local size=256;ox=(ox or 0)%size;oy=(oy or 0)%size
 for ty=y-oy,y+h,size do for tx=x-ox,x+w,size do ui:drawTextureScaled(t,tx,ty,size,size,a,c[1],c[2],c[3]) end end
 ui:clearStencilRect()
end
local function screw(ui,x,y)
 Skin.Rounded(ui,x-3,y-3,7,7,3,P.chassisDark,1)
 ui:drawRect(x-2,y,5,1,1,.30,.31,.27)
end
-- Rugged chassis around the screen. Separate pieces never cover the screen.
function D.Chassis(ui)
 local w,h=ui.width,ui.height;local b=D.BEZEL;local t=now()
 local ox,oy,ow,oh=-b.side,-b.top,w+2*b.side,h+b.top+b.bottom
 -- Shell pieces: top/bottom slabs and side rails; the screen area stays open.
 rounded(ui,ox-2,oy-2,ow+4,b.top+12,16,P.rubber,1);rounded(ui,ox-2,h-10,ow+4,b.bottom+12,16,P.rubber,1)
 ui:drawRect(ox-2,oy+14,b.side+2,oh-28,1,P.rubber[1],P.rubber[2],P.rubber[3]);ui:drawRect(w,oy+14,b.side+2,oh-28,1,P.rubber[1],P.rubber[2],P.rubber[3])
 rounded(ui,ox,oy,ow,b.top+10,14,P.chassis,1);rounded(ui,ox,h-8,ow,b.bottom+8,14,P.chassis,1)
 ui:drawRect(ox,oy+14,b.side,oh-28,1,P.chassis[1],P.chassis[2],P.chassis[3]);ui:drawRect(w,oy+14,b.side,oh-28,1,P.chassis[1],P.chassis[2],P.chassis[3])
 -- Light top edge and darker lower lip give the shell some depth.
 ui:drawRect(ox+14,oy+1,ow-28,1,.55,P.chassisLight[1],P.chassisLight[2],P.chassisLight[3])
 ui:drawRect(ox+14,oy+oh-2,ow-28,1,.8,P.chassisDark[1],P.chassisDark[2],P.chassisDark[3])
 Skin.Grain(ui,ox,oy,ow,b.top,.22);Skin.Grain(ui,ox,h,ow,b.bottom,.22)
 -- Rubber corner bumpers.
 for _,c in ipairs({{ox-2,oy-2},{ox+ow-26,oy-2},{ox-2,oy+oh-26},{ox+ow-26,oy+oh-26}}) do rounded(ui,c[1],c[2],28,28,12,{.075,.080,.068},1);rounded(ui,c[1]+3,c[2]+3,22,22,10,P.chassis,1) end
 -- Recessed screen frame.
 for _,r in ipairs({{-7,-7,w+14,7},{-7,h,w+14,7},{-7,0,7,h},{w,0,7,h}}) do ui:drawRect(r[1],r[2],r[3],r[4],1,P.chassisDark[1],P.chassisDark[2],P.chassisDark[3]) end
 ui:drawRectBorder(-2,-2,w+4,h+4,.9,.03,.05,.04)
 -- Side grips.
 local gy=math.floor(h*.32)
 for i=0,math.floor(h*.36/7) do
  ui:drawRect(-13,gy+i*7,6,2,1,P.chassisDark[1],P.chassisDark[2],P.chassisDark[3])
  ui:drawRect(w+7,gy+i*7,6,2,1,P.chassisDark[1],P.chassisDark[2],P.chassisDark[3])
 end
 -- Top bezel: model plate, status LEDs.
 do
  local tm=getTextManager();local model='SURVIVOR PDA  MK-II';local mw=tm:MeasureStringX(UIFont.Small,model)
  ui:drawText(model,18,-25,.66,.70,.60,1,UIFont.Small)
  local okL,link=pcall(getText,'UI_PRPGE_PlateLink');if not okL or type(link)~='string' or link=='UI_PRPGE_PlateLink' then link='LINKED TO SURVIVOR.NET' end
  -- Resolve the optional access module at most once every five seconds, not twice per render.
  local Acc=D._access
  if Acc==nil and (D._accessTryAt==nil or t-D._accessTryAt>=5) then
   D._accessTryAt=t
   local okA,loaded=pcall(require,'PRPGE_PDAAccess')
   if okA and type(loaded)=='table' then D._access=loaded;Acc=loaded end
  end
  local nolink=Acc and type(Acc.NetworkOn)=='function' and not Acc.NetworkOn() or false
  if nolink then local okN,n=pcall(getText,'UI_PRPGE_PlateNoLink');link=(okN and type(n)=='string' and n~='UI_PRPGE_PlateNoLink') and n or 'NO LINK TO SURVIVOR.NET' end
  local lx=18+mw+22
  local room=w-236-lx
  if room>40 then
   local blink=not D.Animated() or math.floor(t*1.5)%2==0;local c=nolink and {1,.30,.30} or P.phosphor
   ui:drawRect(lx-12,-25+(tm:MeasureStringY(UIFont.Small,'Ag')-5)/2,5,5,blink and 1 or .35,c[1],c[2],c[3])
   local lw=tm:MeasureStringX(UIFont.Small,link);local sc=math.min(1,room/math.max(1,lw))
   local lr,lg,lb=D.Recolor(.40,.55,.46);ui:drawTextZoomed(link,lx,-25,sc,lr,lg,lb,1,UIFont.Small)
  end
 end
 local anim=D.Animated();local pulse=anim and .55+.45*math.sin(t*2.2) or .9
 local busy=ui._pda and ((ui._pda.activity or 0)>t or ui._pda.drag or ui._pda.resize)
 local pc=P.phosphor
 local leds={{pc[1],pc[2],pc[3],pulse},{.98,.70,.25,(ui.skillPoints or 0)>0 and (anim and .6+.4*math.sin(t*5) or 1) or .12},{.35,.65,1,busy and 1 or .12},{.95,.30,.25,ui._pda and ui._pda.drag and 1 or .12}}
 for i,l in ipairs(leds) do
  local lx=w-30-(i-1)*18
  if l[4]>.3 then ui:drawTextureScaled(tex.glow,lx-8,-24,22,22,.45*l[4],l[1],l[2],l[3]) end
  rounded(ui,lx-1,-18,8,8,4,{l[1]*l[4],l[2]*l[4],l[3]*l[4]},1)
 end
 -- Bottom bezel: speaker grille and corner screws.
 for i=-5,5 do rounded(ui,w/2+i*11-3,h+12,6,10,3,P.chassisDark,1) end
 for _,s in ipairs({{-8,14},{w+8,14},{-8,h-14},{w+8,h-14}}) do screw(ui,s[1],s[2]) end
end
-- Phosphor screen background, under every panel and node.
function D.Screen(ui)
 local w,h=ui.width,ui.height;local t=now()
 ui:drawRect(0,0,w,h,.90,P.screen[1],P.screen[2],P.screen[3])
 if tex.glow then ui:drawTextureScaled(tex.glow,w*.1,-h*.25,w*.8,h*1.5,.10,P.phosphor[1],P.phosphor[2],P.phosphor[3]) end
 -- Static flickers at ~12 frames per second; offsets keep tiles from repeating visibly.
 local frame=math.floor(t*12)
 local n=tex.noise[frame%3+1]
 local glitch=(math.floor(t/4)%10==0) and (t%4)<.12
 if D.FX()==D.FX_FULL then tile(ui,n,0,0,w,h,(frame*97)%256,(frame*57)%256,glitch and .34 or .18,P.phosphor) end
 tile(ui,tex.scan,0,0,w,h,0,0,.85,{1,1,1})
end
-- Map well: grid that pans/zooms with the tree, range rings and a radar ping.
function D.MapGrid(ui,m)
 ui:drawRect(m.x,m.y,m.w,m.h,.42,P.well[1],P.well[2],P.well[3])
 local z=ui.zoom or 1;local cx=m.x+m.w/2+(ui.panX or 0);local cy=m.y+m.h/2+(ui.panY or 0)
 local spacing=250
 while spacing*z<34 do spacing=spacing*2 end
 while spacing*z>120 and spacing>16 do spacing=spacing/2 end
 local s=spacing*z;local c=P.phosphor
 ui:setStencilRect(m.x,m.y,m.w,m.h)
 local k=math.ceil((m.x-cx)/s)
 for x=cx+k*s,m.x+m.w,s do
  local major=math.floor((x-cx)/s+.5)%5==0
  ui:drawRect(x,m.y,1,m.h,major and .10 or .045,c[1],c[2],c[3])
 end
 k=math.ceil((m.y-cy)/s)
 for y=cy+k*s,m.y+m.h,s do
  local major=math.floor((y-cy)/s+.5)%5==0
  ui:drawRect(m.x,y,m.w,1,major and .10 or .045,c[1],c[2],c[3])
 end
 if tex.ring then
  local far=0
  for _,p in ipairs({{m.x,m.y},{m.x+m.w,m.y},{m.x,m.y+m.h},{m.x+m.w,m.y+m.h}}) do far=math.max(far,math.sqrt((p[1]-cx)^2+(p[2]-cy)^2)) end
  local near=math.max(0,math.max(m.x-cx,cx-m.x-m.w,0)^2+math.max(m.y-cy,cy-m.y-m.h,0)^2)^.5
  for i=1,8 do
   local r=i*450*z
   if r>near-4 and r<far+4 and r<5000 then ui:drawTextureScaled(tex.ring,cx-r,cy-r,r*2,r*2,i%2==0 and .09 or .05,c[1],c[2],c[3]) end
  end
  -- Expanding ping from the Start node every 4 seconds.
  local phase=D.Animated() and (now()%4)/4 or 0;local r=phase*math.min(far,3600*z)
  if r>near and r>6 then ui:drawTextureScaled(tex.ring,cx-r,cy-r,r*2,r*2,.16*(1-phase),c[1],c[2],c[3]) end
 end
 ui:drawRect(cx-7,cy,15,1,.35,c[1],c[2],c[3]);ui:drawRect(cx,cy-7,1,15,.35,c[1],c[2],c[3])
 ui:clearStencilRect()
end
-- HUD-style translucent panel with bracket corners.
function D.Panel(ui,x,y,w,h,accent)
 local e=accent or P.edge
 rounded(ui,x,y,w,h,7,P.panel,.80)
 ui:drawRectBorder(x,y,w,h,.38,e[1],e[2],e[3])
 local l=math.min(16,w/4,h/4)
 for _,c in ipairs({{x,y,1,1},{x+w,y,-1,1},{x,y+h,1,-1},{x+w,y+h,-1,-1}}) do
  local cx,cy,dx,dy=c[1],c[2],c[3],c[4]
  ui:drawRect(dx>0 and cx or cx-l,dy>0 and cy or cy-2,l,2,.9,e[1],e[2],e[3])
  ui:drawRect(dx>0 and cx or cx-2,dy>0 and cy or cy-l,2,l,.9,e[1],e[2],e[3])
 end
end
-- Status bar: clock, signal, battery; hardware keys; drag grip.
-- v0.10.50: first n characters of a text without splitting a multi-byte letter
-- (desktop Lua tests use UTF-8 bytes; in the game every character is one unit).
function D.Cut(s,n)
 s=tostring(s or '');n=math.max(0,math.min(#s,math.floor(n or 0)))
 while n>0 and n<#s do local b=s:byte(n+1);if b and b>=128 and b<192 then n=n+1 else break end end
 return s:sub(1,n)
end
-- v0.10.51: tab pages laid out at least this tall; a smaller PDA scrolls them.
D.PAGE_MIN={home=900,danger=860,settings=860}
D.SCROLL_W=12
function D.PageNeed(ui,tab)
 local vis=ui.height-90;return math.max(vis,D.PAGE_MIN[tab or D.Tab] or vis),vis
end
function D.PageRect(ui)
 local need,vis=D.PageNeed(ui)
 local s=ui._pageScroll or 0
 return {x=14,y=76-s,w=ui.width-28-(need>vis and D.SCROLL_W or 0),h=need}
end
function D.Header(ui,mx,my)
 local w=ui.width;local c=P.accent;local a=ui._pda
 -- Drag handle in the middle of the header.
 local controls=D.Controls(ui)
 -- v0.10.50: the grip sits in the gap between the tabs and the clock.
 local left=(ui._tabsRight or 0)+8;local right=controls[3].x-8
 local hx=math.floor((left+right)/2)
 if right-left>=56 then for i=-1,1 do ui:drawRect(hx-22,30+i*5,44,2,(a and a.drag) and .95 or .40,c[1],c[2],c[3]) end end
 -- Game clock and battery/signal glyphs left of the keys.
 local gt=getGameTime and getGameTime()
 if gt and gt.getHour then
  local clock=string.format('%02d:%02d',gt:getHour(),gt.getMinutes and gt:getMinutes() or 0)
  -- v0.10.51: on the top bezel, left of the status LEDs.
  local sx=w-226
  ui:drawText(clock,sx,-25,c[1],c[2],c[3],1,UIFont.Small)
  for i=1,4 do ui:drawRect(sx+50+i*6,-10-i*4,4,i*4,i<=3 and .9 or .3,c[1],c[2],c[3]) end
  ui:drawRectBorder(sx+88,-22,26,12,.9,c[1],c[2],c[3]);ui:drawRect(sx+114,-19,2,6,.9,c[1],c[2],c[3])
  local level=PRPGE_PDABattery and PRPGE_PDABattery.Level and PRPGE_PDABattery.Level(ui.player)
  if level then
   -- v0.10.56: battery charge (green / amber below 35% / red below 15%, blinking below 5%).
   local bc=level<.15 and {1,.30,.25} or level<.35 and {1,.70,.26} or c
   local on=level>=.05 or math.floor(now()*3)%2==0
   if on then ui:drawRect(sx+91,-19,math.max(1,20*level),6,.9,bc[1],bc[2],bc[3]) end
   local pct=tostring(math.floor(level*100+.5))..'%'
   ui:drawText(pct,sx-8-getTextManager():MeasureStringX(UIFont.Small,pct),-25,bc[1],bc[2],bc[3],1,UIFont.Small)
   ui._batteryLevel=level
  else
   for i=0,2 do ui:drawRect(sx+91+i*7,-19,5,6,.85,c[1],c[2],c[3]) end
   ui._batteryLevel=nil
  end
 end
 for _,r in ipairs(controls) do
  local hover=inside(mx,my,r);local pressed=a and a.pressed==r.id
  rounded(ui,r.x,r.y,r.w,r.h,6,pressed and P.edge or hover and P.buttonHover or P.button,1)
  ui:drawRectBorder(r.x,r.y,r.w,r.h,.55,P.edge[1],P.edge[2],P.edge[3])
  local x0,y0=r.x+r.w/2,r.y+r.h/2
  if r.id=='smaller' or r.id=='bigger' then
   -- Frame glyph: small or large screen.
   local s=r.id=='smaller' and 6 or 10
   ui:drawRectBorder(x0-s,y0-s*.7,s*2,s*1.4,1,c[1],c[2],c[3])
   ui:drawRect(x0-3,y0,6,1,1,c[1],c[2],c[3])
   if r.id=='bigger' then ui:drawRect(x0,y0-3,1,6,1,c[1],c[2],c[3]) end
  else
   -- Restore default size and centre.
   ui:drawRectBorder(x0-8,y0-6,16,12,1,c[1],c[2],c[3]);ui:drawRect(x0-2,y0-2,4,4,1,c[1],c[2],c[3])
  end
 end
 local g=D.Grip(ui)
 for i=1,3 do ui:drawRect(g.x+g.w-4-i*6,g.y+g.h-4,i*6,2,.7,c[1],c[2],c[3]);ui:drawRect(g.x+g.w-4,g.y+g.h-4-i*6,2,i*6,.7,c[1],c[2],c[3]) end
end
----------------------------------------------------------------------------
-- Interactive feedback (all cheap: a few rects/texture draws per frame).
----------------------------------------------------------------------------
-- Any press on the screen: touch ripple and the blue activity LED.
D.USE_TIME=2.5
function D.Touch(ui,x,y)
 local a=ui._pda;if not a then return end
 a.activity=now()+.18
 -- The survivor works the PDA for a moment (see the action's pose).
 a.useUntil=now()+D.USE_TIME
 if D.FX()==D.FX_FULL and x>=0 and y>=0 and x<ui.width and y<ui.height then
  table.insert(a.fx,{kind='ripple',x=x,y=y,t=now()})
  if #a.fx>24 then table.remove(a.fx,1) end
 end
end
local function brackets(ui,x,y,w,h,l,a,c)
 for _,k in ipairs({{x,y,1,1},{x+w,y,-1,1},{x,y+h,1,-1},{x+w,y+h,-1,-1}}) do
  local cx,cy,dx,dy=k[1],k[2],k[3],k[4]
  ui:drawRect(dx>0 and cx or cx-l,dy>0 and cy or cy-2,l,2,a,c[1],c[2],c[3])
  ui:drawRect(dx>0 and cx or cx-2,dy>0 and cy or cy-l,2,l,a,c[1],c[2],c[3])
 end
end
-- Targeting reticle on the hovered node; the tree calls this before its tooltip.
function D.Reticle(ui,n)
 local m=ui._layout and ui._layout.map;if not n or not m or not ui._pda then return end
 local t=now();local x,y,size=ui:getNodeScreenPos(n,0,0,ui.zoom)
 local p=D.Animated() and .5+.5*math.sin(t*7) or 1;local s=size+10+4*p
 ui:setStencilRect(m.x,m.y,m.w,m.h)
 brackets(ui,x-s/2,y-s/2,s,s,math.max(6,s*.22),.75+.25*p,P.accent)
 ui:drawRect(x-s/2-10,y,6,1,.7,P.accent[1],P.accent[2],P.accent[3]);ui:drawRect(x+s/2+4,y,6,1,.7,P.accent[1],P.accent[2],P.accent[3])
 ui:clearStencilRect()
end
local function L(key,fallback)
 local ok,s=pcall(getText,'UI_PRPGE_'..key);if ok and type(s)=='string' and s~='UI_PRPGE_'..key then return s end;return fallback
end
-- One status fact at a time (label muted + value bright), cross-faded every
-- 3 s with position dots. Measured and scaled so no translation can overflow.
-- Small rugged-device frame with a phosphor screen, shared by the external
-- HUDs and the launcher. fade multiplies every alpha (toasts fade in/out).
function D.MiniShell(ui,x,y,w,h,accent,opacity,pulse,fade)
 local f=fade or 1;local a=(opacity or .92)*f;local e=accent or P.edge
 rounded(ui,x,y,w,h,10,P.rubber,.95*f)
 rounded(ui,x+2,y+2,w-4,h-4,8,P.chassis,.95*f)
 local sx,sy,sw,sh=x+5,y+5,w-10,h-10
 rounded(ui,sx,sy,sw,sh,6,P.screen,a)
 if tex.glow then ui:drawTextureScaled(tex.glow,sx,sy-sh*.5,sw,sh*2,.10*f,e[1],e[2],e[3]) end
 if tex.scan and sw>8 and sh>8 then tile(ui,tex.scan,sx,sy,sw,sh,0,0,.55*f,{1,1,1}) end
 ui:drawRectBorder(sx,sy,sw,sh,.35*f,e[1],e[2],e[3])
 brackets(ui,sx+2,sy+2,sw-4,sh-4,math.max(4,math.min(10,sh/3)),.8*f,e)
 local led=pulse and (.55+.45*math.sin(now()*4)) or .45
 ui:drawRect(x+w-12,y+2,6,2,led*f,e[1],e[2],e[3])
end
function D.StatusItems(ui)
 local st=ui._snapshot or {}
 return {{L('PDATicker_SP','SP'),tostring(math.floor(tonumber(ui.skillPoints) or 0))},
  {L('PDATicker_Level','LVL'),tostring(math.floor(tonumber(st.level) or 1))},
  {L('PDATicker_Nodes','NODES'),tostring(ui._effectModel and ui._effectModel.owned or 0)},
  {L('PDATicker_Prestige','PRESTIGE'),tostring((st.prestige and st.prestige.rank) or 0)},
  {L('PDATicker_Link','LINK OK'),''}}
end
function D.StatusLine(ui,t)
 local r=ui._layout and ui._layout.right;if not r then return end
 local x,y,w,h=r.x+4,r.y+r.h+12,r.w-44,24
 if w<60 or y+h>ui.height-2 then return end
 local items=D.StatusItems(ui);local n=#items
 local idx=math.floor(t/3)%n+1;local k=(t%3)/3
 local alpha=math.min(1,k/.08,(1-k)/.08)
 ui:drawRect(x,y,w,h,.62,P.row[1],P.row[2],P.row[3])
 ui:drawRect(x,y,2,h,.9,P.accent[1],P.accent[2],P.accent[3])
 local dots=n*8+6;local avail=w-dots-14
 for i=1,n do ui:drawRect(x+w-dots+(i-1)*8,y+h/2-2,4,4,i==idx and .95 or .30,P.accent[1],P.accent[2],P.accent[3]) end
 local tm=getTextManager();local label,value=items[idx][1],items[idx][2]
 local gap=value~='' and tm:MeasureStringX(UIFont.Small,'  ') or 0
 local lw,vw=tm:MeasureStringX(UIFont.Small,label),value~='' and tm:MeasureStringX(UIFont.Small,value) or 0
 local scale=math.min(1,avail/math.max(1,lw+gap+vw))
 local ty=y+(h-tm:MeasureStringY(UIFont.Small,'Ag')*scale)/2
 ui:drawTextZoomed(label,x+10,ty,scale,P.muted[1],P.muted[2],P.muted[3],alpha,UIFont.Small)
 if value~='' then ui:drawTextZoomed(value,x+10+(lw+gap)*scale,ty,scale,P.accent[1],P.accent[2],P.accent[3],alpha,UIFont.Small) end
 ui._statusLine={x=x,y=y,w=w,h=h,scale=scale,width=(lw+gap+vw)*scale,avail=avail}
end
function D.Effects(ui,t)
 local a=ui._pda;local m=ui._layout and ui._layout.map
 -- Touch ripples, purchase bursts and denied flashes.
 local keep={}
 for _,f in ipairs(a.fx) do
  local age=t-f.t
  if f.kind=='ripple' and age<.38 then
   local k=age/.38;local r=6+34*k
   if tex.ring then ui:drawTextureScaled(tex.ring,f.x-r,f.y-r,r*2,r*2,.55*(1-k),P.accent[1],P.accent[2],P.accent[3]) end
   keep[#keep+1]=f
  elseif f.kind~='ripple' and age<.7 then
   local k=age/.7;local c=f.kind=='deny' and {1,.32,.26} or f.kind=='owned' and P.text or P.accent
   if tex.ring then
    for i=0,1 do
     local r=f.size*(.55+.9*math.min(1,k+i*.18))
     ui:drawTextureScaled(tex.ring,f.x-r,f.y-r,r*2,r*2,(f.kind=='deny' and .8 or .65)*(1-k),c[1],c[2],c[3])
    end
   end
   if f.kind=='deny' and age<.25 then brackets(ui,f.x-f.size/2-4,f.y-f.size/2-4,f.size+8,f.size+8,8,.9,c) end
   keep[#keep+1]=f
  end
 end
 a.fx=keep
 -- A soft tick on each new hovered target (the reticle is drawn under the tooltip).
 local n=ui.hoveredNode
 if n~=a.hovered then a.hovered=n;if n then D.Sound('Hover') end end
 -- Boot text typed over the map for the first second after power-on.
 if a.bootAt and m then
  local age=t-a.bootAt
  if age<1.9 then
   local alpha=age<1.4 and 1 or 1-(age-1.4)/.5
   local lines={L('PDABoot1','SURVIVOR NET // RPG-PDA MK-II'),L('PDABoot2','LINK ............ OK'),L('PDABoot3','SKILL MATRIX ..... 263'),L('PDABoot4','> READY')}
   local shown=math.floor(clamp((age-.25)/.22,0,#lines))
   if shown>0 then
    local tm=getTextManager();local widest=0
    for i=1,#lines do widest=math.max(widest,tm:MeasureStringX(UIFont.Small,lines[i]..'_')) end
    local scale=math.min(1,(m.w-48)/math.max(1,widest));local lh=math.ceil(18*scale)
    ui:drawRect(m.x+12,m.y+12,widest*scale+20,14+shown*lh,.78*alpha,P.screen[1],P.screen[2],P.screen[3])
    for i=1,shown do
     local s=lines[i];if i==shown and age<1.4 and math.floor(t*4)%2==0 then s=s..'_' end
     ui:drawTextZoomed(s,m.x+22,m.y+18+(i-1)*lh,scale,P.accent[1],P.accent[2],P.accent[3],alpha,UIFont.Small)
    end
   end
  end
 end
 -- Rare, silent picture tear (about every 40 s for a tenth of a second).
 if D.FX()==D.FX_FULL and (math.floor(t/4)%10==0) and (t%4)<.12 then
  local seed=math.floor(t*30)
  for i=1,2 do ui:drawRect(0,(seed*37*i)%ui.height,ui.width,1+i,.12,P.accent[1],P.accent[2],P.accent[3]) end
 end
 if D.Tab=='tree' and not D.DockActive(ui) then D.StatusLine(ui,t) end
end
----------------------------------------------------------------------------
-- Multiplayer: let nearby players see/hear that someone is using a PDA.
----------------------------------------------------------------------------
D.NET='PRPGEPDA'
local lastBeat=0
function D.Broadcast(on,pose)
 if not (isClient and isClient()) or not sendClientCommand then return false end
 local p=getSpecificPlayer and getSpecificPlayer(0);if not p then return false end
 if pose then D._pose=pose end
 lastBeat=now();pcall(sendClientCommand,p,D.NET,'State',{on=on==true,pose=on and (D._pose or 'read') or nil})
 return true
end
-- Heartbeat while open keeps the remote indicator alive (server rate-limits).
function D.Heartbeat(ui)
 if ui and ui._pda and ui._pda.phase=='ready' and now()-lastBeat>=6 then D.Broadcast(true) end
end
local remote={}
function D.Remote(module,command,args)
 if module~=D.NET or command~='State' or type(args)~='table' then return end
 local id=tonumber(args.id);if not id then return end
 local p=getPlayerByOnlineID and getPlayerByOnlineID(id)
 if not p or (p.isLocalPlayer and p:isLocalPlayer()) then return end
 if args.on==true then
  if not remote[id] then pcall(function() p:getEmitter():playSound('PRPGE_PDA_World') end) end
  remote[id]={until_=now()+14,shown=remote[id] and remote[id].shown or -math.huge,pose=(args.pose=='use' or args.pose=='read') and args.pose or 'read'}
 else remote[id]=nil end
end
function D.RemoteTick()
 local t=now()
 for id,r in pairs(remote) do
  local p=getPlayerByOnlineID and getPlayerByOnlineID(id)
  if not p or t>r.until_ then remote[id]=nil
  elseif t-r.shown>=8 then
   r.shown=t;pcall(function() p:addLineChatElement('[ PDA ]',.45,1,.65) end)
  end
 end
end
D._remote=remote
----------------------------------------------------------------------------
-- Screens: RPG windows opened while the PDA is up become a PDA page. The skill
-- tree / Dossier is replaced by the window, under a tab named after it and a
-- BACK key; changing page plays the code transition. The windows' own code is
-- untouched: they are placed, z-ordered and (when needed) the PDA grows so all
-- of their content is visible. Only one page is shown at a time (newest first).
----------------------------------------------------------------------------
-- {how to find the live instance, title key, fill = take the whole PDA screen}
D.DOCK={
 {get=function() return RPG_RandomboxRevealUI and RPG_RandomboxRevealUI.instance end,forget=function() if RPG_RandomboxRevealUI then RPG_RandomboxRevealUI.instance=nil end end,fill=true,key='ScreenBox',fallback='MYSTERY BOX',icon='Box'},
 {get=function() return RPG_RandomboxOddsUI and RPG_RandomboxOddsUI.instance end,forget=function() if RPG_RandomboxOddsUI then RPG_RandomboxOddsUI.instance=nil end end,key='ScreenOdds',fallback='BOX ODDS',icon='Box'},
 {mod='RPG_Client_BoxAdminUI',key='ScreenBoxAdmin',fallback='BOX EDITOR',icon='Box'},
 {mod='RPG_Client_GeneEditingUI',key='ScreenGenes',fallback='GENE EDITING'},
 {mod='RPG_Client_DimensionalVaultUI',key='ScreenVault',fallback='DIMENSIONAL VAULT'},
 {mod='PRPGE_SettingsPanel',key='ScreenSettings',fallback='SERVER SETTINGS',icon='Server'},
 -- v0.10.73: the trader stock editor opens on the PDA screen, in front (it was left behind the PDA).
 {mod='PRPGE_TraderPoolUI',key='ScreenTraderPool',fallback='TRADER STOCK',icon='Trader'},
}
local function dockInstance(e,ui)
 if e.get then local ok,v=pcall(e.get,ui);return ok and v or nil end
 local ok,M=pcall(require,e.mod);return ok and type(M)=='table' and M.instance or nil
end
D.SCREEN_HEADER=36
-- Page header (back key + title) and the page body under it.
function D.ScreenBar(ui) return {x=14,y=72,w=ui.width-28,h=D.SCREEN_HEADER} end
function D.DockRect(ui) local hb=D.SCREEN_HEADER+6;return {x=14,y=72+hb,w=ui.width-28,h=ui.height-84-hb} end
function D.BackRect(ui)
 local label=L('ScreenBack','BACK');local w=getTextManager():MeasureStringX(UIFont.Small,label)+46
 return {x=20,y=76,w=w,h=28,label=label}
end
local docked=setmetatable({},{__mode='k'})
D._docked=docked
local OFF=-20000
local serial=0
-- A window that was closed with removeFromUIManager can still report visible.
local function inUI(w,list)
 if not list or not list.contains or not w.javaObject then return true end
 local ok,v=pcall(function() return list:contains(w.javaObject) end)
 return not ok or v
end
local function uiList() if UIManager and UIManager.getUI then local ok,l=pcall(UIManager.getUI);if ok then return l end end end
-- Code transition between pages (tabs, open/close of a window page).
function D.Transition(ui,title)
 local a=ui and ui._pda;if not a then return end
 if a.trans and a.trans.kind=='claim' and D.TransitionActive(ui) then return end
 a.trans={t=now(),title=title or ''}
 D.Sound('Static')
end
function D.TransitionActive(ui)
 local a=ui and ui._pda;local tr=a and a.trans
 return tr and now()-tr.t<D.TransDuration(tr)
end
-- Grow the PDA (temporarily) so a fixed-size window fits on its page.
local function fit(ui,w)
 local need_w=w.width+28+24;local need_h=w.height+84+D.SCREEN_HEADER+6+16
 if ui.width>=need_w and ui.height>=need_h then return end
 local sw,sh=screen();local b=D.BEZEL
 if not ui._screenRestore then ui._screenRestore={w=ui.width,h=ui.height,x=ui.x,y=ui._pda and ui._pda.y or ui.y} end
 local nw=math.min(math.max(ui.width,need_w),sw-2*b.side);local nh=math.min(math.max(ui.height,need_h),sh-b.top-b.bottom)
 local cx,cy=ui.x+ui.width/2,(ui._pda and ui._pda.y or ui.y)+ui.height/2
 local x,y=D.Clamp(cx-nw/2,cy-nh/2,nw,nh)
 ui:setWidth(nw);ui:setHeight(nh);ui:setX(x);ui:setY(y);if ui._pda then ui._pda.y=y end
end
function D.RestoreScreenSize(ui)
 local r=ui and ui._screenRestore;if not r then return end
 ui._screenRestore=nil
 ui:setWidth(r.w);ui:setHeight(r.h);ui:setX(r.x);ui:setY(r.y);if ui._pda then ui._pda.y=r.y end
end
local function release(w,info)
 w._pdaDock=nil;w._pdaParked=nil;w.moveWithMouse=info.move;w.keepOnScreen=info.keep
end
-- Called every frame while the PDA is open; returns the active pages (newest last).
function D.DockTick(ui,force)
 local a=ui and ui._pda
 if not ui or not a or a.phase~='ready' then return ui and ui._pdaDocked or {} end
 local nowAt=now()
 local active=ui._pdaDocked
 if type(active)~='table' then active={};ui._pdaDocked=active end
 -- Discover windows and inspect UIManager only four times per second. Their docking positions
 -- are still updated every frame below, so PDA movement and transitions remain smooth.
 local refresh=force==true or a.dockCheckAt==nil or nowAt-a.dockCheckAt>=0.25
 if refresh then
  a.dockCheckAt=nowAt
  local list=uiList()
  local seen=ui._pdaDockSeen
  if type(seen)~='table' then seen={};ui._pdaDockSeen=seen end
  for w in pairs(seen) do seen[w]=nil end
  for i=#active,1,-1 do active[i]=nil end
  for _,e in ipairs(D.DOCK) do
   local w=dockInstance(e,ui)
   -- A newly opened window may join UIManager one frame after addToUIManager; the next refresh
   -- discovers it without repeating module/UIManager lookups on every render frame.
   if w and w~=ui and docked[w] and w.javaObject and not inUI(w,list) then
    if e.forget then pcall(e.forget,w) elseif e.mod then local okM,Mo=pcall(require,e.mod);if okM and type(Mo)=='table' and Mo.instance==w then Mo.instance=nil end end
    w=nil
   end
   if w and w~=ui and not seen[w] and w.isVisible and w:isVisible() and w.javaObject and inUI(w,list) then
    seen[w]=true
    if not docked[w] then
     serial=serial+1
     local keep=w.keepOnScreen;if w._pdaKeepOrig~=nil then keep=w._pdaKeepOrig;w._pdaKeepOrig=nil end
     docked[w]={move=w.moveWithMouse,keep=keep,x=w.x,y=w.y,w=w.width,h=w.height,fill=e.fill,entry=e,order=serial}
     w.moveWithMouse=false;w.keepOnScreen=false;w._pdaDock=true
    end
    active[#active+1]=w
   end
  end
  for w,info in pairs(docked) do
   if not seen[w] then docked[w]=nil;release(w,info) end
  end
  table.sort(active,function(a,b) return docked[a].order<docked[b].order end)
  local top=active[#active]
  if top~=ui._pdaTop then
   ui._pdaTop=top
   local info=top and docked[top]
   D.Transition(ui,info and L(info.entry.key,info.entry.fallback) or nil)
   if top and not info.fill then fit(ui,top) end
   if not top then D.RestoreScreenSize(ui) end
  end
 end
 local top=ui._pdaTop
 local b=D.DockRect(ui);local ax,ay=ui:getAbsoluteX(),ui:getAbsoluteY()
 local hidden=D.TransitionActive(ui)
 for _,w in ipairs(active) do
  local info=docked[w]
  w._pdaWaiting=nil
  w._pdaParked=(w~=top or hidden)
  if w~=top or hidden then
   w:setX(OFF);w:setY(OFF)
  elseif info.fill then
   w._pdaDockW,w._pdaDockH=b.w,b.h
   w:setX(ax+b.x);w:setY(ay+b.y)
  else
   w:setX(math.floor(ax+b.x+math.max(0,(b.w-w.width)/2)));w:setY(math.floor(ay+b.y+math.max(0,(b.h-w.height)/2)))
  end
  if w==top and not hidden and w.bringToTop then w:bringToTop() end
 end
 return active
end
function D.ScreenTitle(ui)
 local top=ui and ui._pdaTop;local info=top and docked[top]
 return info and L(info.entry.key,info.entry.fallback) or '',info and info.entry.icon
end
-- BACK: close the page's window with its own close handler.
function D.Back(ui)
 local w=ui and ui._pdaTop;if not w then return false end
 D.Sound('Key')
 local closed=false
 for _,name in ipairs({'onCloseX','close','onClose'}) do
  -- 1.0.10 (player report: the Dimensional Vault no longer opened): the game's panel close() only hides the window,
  -- so its module kept a hidden instance and never made a new one; the window's own close comes first
  local f=w[name]
  local inherited=name=='close' and ((ISPanel and f==ISPanel.close) or (ISCollapsableWindow and f==ISCollapsableWindow.close))
  if not closed and type(f)=='function' and not inherited then closed=pcall(f,w) end
 end
 if not closed or (w.isVisible and w:isVisible() and inUI(w,uiList())) then
  pcall(function() w:setVisible(false) end)
 end
 -- 1.0.10: a module still holding the window it no longer shows forgets it, so its next open makes a new one
 for _,e in ipairs(D.DOCK) do
  if e.mod then local ok,M=pcall(require,e.mod);if ok and type(M)=='table' and M.instance==w then pcall(function() w:removeFromUIManager() end);M.instance=nil end end
 end
 D.DockTick(ui,true)
 return true
end
-- PDA closing: give every docked window back its own behaviour and size.
function D.Undock(ui)
 for w,info in pairs(docked) do
  release(w,info)
  if info.fill then
   -- A size different from the screen makes its own render re-centre to it.
   pcall(function() w:setX(0);w:setY(0);w:setWidth(1);w:setHeight(1) end)
  else pcall(function() w:setX(info.x);w:setY(info.y) end) end
  docked[w]=nil
 end
 if ui then ui._pdaDocked=nil;ui._pdaDockSeen=nil;ui._pdaTop=nil end
end
function D.DockActive(ui) return ui and ui._pdaDocked and #ui._pdaDocked>0 end
-- The page itself: header with BACK and title, phosphor body behind the window.
function D.DrawScreen(ui,mx,my)
 local bar=D.ScreenBar(ui);local b=D.DockRect(ui);local t=now();local c=P.accent
 D.Panel(ui,bar.x,bar.y,bar.w,bar.h,P.edge)
 local back=D.BackRect(ui);ui._backRect=back
 local hover=inside(mx or -1,my or -1,back)
 rounded(ui,back.x,back.y,back.w,back.h,6,hover and P.buttonHover or P.button,1)
 ui:drawRectBorder(back.x,back.y,back.w,back.h,hover and .95 or .6,c[1],c[2],c[3])
 local gx,gy=back.x+14,back.y+back.h/2
 ui:drawLineRect(gx+8,gy-7,gx,gy,c[1],c[2],c[3],1);ui:drawLineRect(gx,gy,gx+8,gy+7,c[1],c[2],c[3],1);ui:drawRect(gx,gy-1,16,2,1,c[1],c[2],c[3])
 ui:drawText(back.label,back.x+34,back.y+(back.h-getTextManager():MeasureStringY(UIFont.Small,'Ag'))/2,P.text[1],P.text[2],P.text[3],1,UIFont.Small)
 local title=D.ScreenTitle(ui)
 local tx=back.x+back.w+18
 ui:drawText(title,tx,bar.y+(bar.h-getTextManager():MeasureStringY(UIFont.Medium,'Ag'))/2,c[1],c[2],c[3],1,UIFont.Medium)
 local live=L('ScreenLive','MODULE ACTIVE');local lw=getTextManager():MeasureStringX(UIFont.Small,live)
 local blink=not D.Animated() or math.floor(t*2)%2==0
 ui:drawRect(bar.x+bar.w-lw-30,bar.y+bar.h/2-3,6,6,blink and 1 or .3,P.phosphor[1],P.phosphor[2],P.phosphor[3])
 ui:drawText(live,bar.x+bar.w-lw-16,bar.y+(bar.h-getTextManager():MeasureStringY(UIFont.Small,'Ag'))/2,P.muted[1],P.muted[2],P.muted[3],1,UIFont.Small)
 -- Body: the phosphor well the window sits on.
 D.Panel(ui,b.x,b.y,b.w,b.h,P.edge)
 D.MapGrid(ui,{x=b.x+2,y=b.y+2,w=b.w-4,h=b.h-4})
 local top=ui._pdaTop;local ax,ay=ui:getAbsoluteX(),ui:getAbsoluteY()
 if top and not D.TransitionActive(ui) and not docked[top].fill then
  local x,y,ww,hh=top.x-ax,top.y-ay,top.width,top.height
  brackets(ui,x-6,y-6,ww+12,hh+12,18,.9,P.phosphor)
 end
end
-- Code transition: hex streams, a typed header and a sweep over the page body.
local HEX='0123456789ABCDEF'
local function hexLine(seed,n)
 local s={}
 for i=1,n do local k=math.floor(((math.sin(seed*12.9898+i*78.233)*43758.5453)%1)*16)+1;s[#s+1]=HEX:sub(k,k);if i%4==0 then s[#s+1]=' ' end end
 return table.concat(s)
end
function D.DrawTransition(ui)
 local a=ui._pda;local tr=a and a.trans;if not tr then return end
 local anim=D.Animated();local dur=D.TransDuration(tr);local age=now()-tr.t
 if age>=dur then a.trans=nil;return end
 if tr.kind=='claim' then return D.DrawClaim(ui,tr,age) end
 if tr.kind=='trade' then return D.DrawTrade(ui,tr,age) end
 local k=age/dur;local r={x=14,y=72,w=ui.width-28,h=ui.height-84}
 local tm=getTextManager();local lh=tm:MeasureStringY(UIFont.Small,'Ag')+2
 local fade=anim and (k<.7 and 1 or 1-(k-.7)/.3) or 1
 ui:drawRect(r.x,r.y,r.w,r.h,.94*fade,P.screen[1],P.screen[2],P.screen[3])
 local c=P.phosphor;local frame=anim and math.floor(age*40) or 0
 local cols=math.max(1,math.floor(r.w/220))
 ui:setStencilRect(r.x,r.y,r.w,r.h)
 for row=0,math.floor(r.h/lh) do
  local y=r.y+6+row*lh
  if not anim or y<r.y+r.h*math.min(1,k*1.6) then
   for col=0,cols-1 do
    local bright=((row+col+frame)%9==0) and 1 or .45
    ui:drawText(hexLine(row*13+col*101+frame,16),r.x+12+col*220,y,c[1],c[2],c[3],bright*.8*fade,UIFont.Small)
   end
  end
 end
 ui:clearStencilRect()
 if anim then
  for i=1,3 do
   local gy=r.y+((math.floor(age*23)*(37+i*53))%math.max(1,r.h));local off=((i*17+math.floor(age*31))%9-4)*3
   ui:drawRect(r.x+math.max(0,off),gy,r.w-math.abs(off),2+i,.18*fade,c[1],c[2],c[3])
  end
 end
 -- Typed loading header.
 local head='> '..L('ScreenLoading','LOADING')..' // '..tostring(tr.title or '')
 local shown=anim and math.max(1,math.floor(#head*math.min(1,k*3))) or #head
 local hw=tm:MeasureStringX(UIFont.Medium,head)+40
 ui:drawRect(r.x+r.w/2-hw/2,r.y+r.h/2-22,hw,44,.92*fade,P.screen[1],P.screen[2],P.screen[3])
 ui:drawRectBorder(r.x+r.w/2-hw/2,r.y+r.h/2-22,hw,44,fade,c[1],c[2],c[3])
 ui:drawText(D.Cut(head,shown)..((anim and math.floor(age*8)%2==0) and '_' or ''),r.x+r.w/2-hw/2+20,r.y+r.h/2-tm:MeasureStringY(UIFont.Medium,'Ag')/2,P.accent[1],P.accent[2],P.accent[3],fade,UIFont.Medium)
 if anim then
  local sy=r.y+r.h*k;ui:drawRect(r.x,sy,r.w,2,.9*fade,c[1],c[2],c[3])
  if tex.glow then ui:drawTextureScaled(tex.glow,r.x,sy-30,r.w,60,.25*fade,c[1],c[2],c[3]) end
 end
end
-- The full-screen reveal measures the screen every frame: while docked it is told
-- the PDA page is the screen, so its own resize + centring code places it there.
function D.InstallRevealDock()
 local R=RPG_RandomboxRevealUI
 if not R or R._PRPGE_DOCK_45 then return end
 for _,name in ipairs({'render','createChildren'}) do
  local f=R[name]
  if f then R[name]=function(self,...)
   if name=='render' then
    -- Paused while parked: the roll and its sounds start when the page is visible.
    local ms=getTimestampMs and getTimestampMs() or 0
    if self._pdaParked and self._parkLast and (self.stage=='rolling' or self.stage=='waiting') and self.began then self.began=self.began+(ms-self._parkLast) end
    self._parkLast=ms
   end
   if not self._pdaDock then return f(self,...) end
   local real=getCore;local core=real and real()
   local fake=setmetatable({getScreenWidth=function() return self._pdaDockW or self.width end,getScreenHeight=function() return self._pdaDockH or self.height end},
    {__index=function(_,k) return function(_,...) return core[k](core,...) end end})
   getCore=function() return fake end
   local ok,err=pcall(f,self,...)
   getCore=real
   if not ok then error(err) end
  end end
 end
 -- Opened outside the PDA: bring the PDA up and play the box inside it.
 local show=R.showNext
 if show then R.showNext=function(...) local r=show(...);pcall(D.RevealAutoOpen);return r end end
 R._PRPGE_DOCK_45=true
end
----------------------------------------------------------------------------
-- v0.10.47: transition timing, claim scene, Mystery Box auto-open.
----------------------------------------------------------------------------
D.TRANS_FULL,D.TRANS_LITE,D.CLAIM_TIME=.40,.22,2.9
local function transDur(tr)
 if tr and tr.kind=='claim' then return D.CLAIM_TIME end
 if tr and tr.kind=='trade' then return D.TRADE_TIME or 2.6 end
 return D.Animated() and D.TRANS_FULL or D.TRANS_LITE
end
D.TransDuration=transDur
-- Page content may appear (3D model etc.) once boot and transitions are over.
function D.ContentReady(ui)
 local a=ui and ui._pda
 if not a then return true end
 if a.phase~='ready' then return false end
 if a.bootAt and now()-a.bootAt<.45 then return false end
 return not D.TransitionActive(ui)
end
function D.SetFX(n) local p=D.LoadPrefs();p.fx=clamp(math.floor(tonumber(n) or 1),1,3);D.SavePrefs();return p.fx end
-- Claim: "sending the item to your inventory", thanks, then back to the tree.
-- The server already granted the item; this scene is presentation only.
function D.Claim(ui,item)
 local a=ui and ui._pda;if not a then return false end
 a.trans={t=now(),kind='claim',title=tostring(item or '')}
 D.Tab='tree';D.Sound('Grow')
 return true
end
local function claimText(ui,s,cx,y,maxW,c,font,alpha)
 local tm=getTextManager();local w=tm:MeasureStringX(font or UIFont.Small,s);local sc=w>maxW and maxW/w or 1
 ui:drawTextZoomed(s,cx-w*sc/2,y,sc,c[1],c[2],c[3],alpha or 1,font or UIFont.Small)
end
local claimTex={}
local function ctex(name)
 if claimTex[name]==nil then claimTex[name]=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_Info'..name..'.png') or false end
 return claimTex[name] or nil
end
function D.DrawClaim(ui,tr,age)
 local anim=D.Animated();local r={x=14,y=72,w=ui.width-28,h=ui.height-84}
 local tm=getTextManager();local lh=tm:MeasureStringY(UIFont.Small,'Ag')+2
 local c=P.phosphor;local amber={1,.75,.30};local k=age/D.CLAIM_TIME
 local fadeIn=math.min(1,age/.15);local fadeOut=k>.92 and (1-(k-.92)/.08) or 1;local f=fadeIn*fadeOut
 ui:drawRect(r.x,r.y,r.w,r.h,.96*f,P.screen[1],P.screen[2],P.screen[3])
 local cx,cy=r.x+r.w/2,r.y+r.h/2
 local send
 if anim then send=age<1.9 else send=k<.5 end
 -- Faint data stream in the background.
 local frame=anim and math.floor(age*30) or 0
 ui:setStencilRect(r.x,r.y,r.w,r.h)
 for row=0,math.floor(r.h/lh) do
  local s='';for i=1,22 do local v=math.floor(((math.sin((row*41+i*7+frame)*12.9898)*43758.5453)%1)*16)+1;s=s..('0123456789ABCDEF'):sub(v,v);if i%2==0 then s=s..' ' end end
  ui:drawText(s,r.x+10+((row*37)%5)*r.w/5,r.y+6+row*lh,c[1],c[2],c[3],.10*f,UIFont.Small)
 end
 ui:clearStencilRect()
 if send then
  local sp=anim and math.min(1,age/1.75) or .5
  local head=L('ClaimSending','SENDING THE ITEM TO YOUR INVENTORY...')
  local shown=anim and math.max(1,math.floor(#head*math.min(1,age*2.6))) or #head
  claimText(ui,D.Cut(head,shown),cx,r.y+r.h*.16,r.w-60,P.accent,UIFont.Medium,f)
  if tr.title~='' then claimText(ui,tr.title,cx,r.y+r.h*.16+lh*1.8,r.w-80,amber,UIFont.Medium,f) end
  -- Parcel flying along a dotted link to the backpack.
  local x0,x1=r.x+r.w*.20,r.x+r.w*.80;local py=cy+10
  for x=x0,x1,14 do
   local on=anim and (((x-x0)/14+frame)%4<1)
   ui:drawRect(x,py,6,3,on and 1 or .35,c[1],c[2],c[3])
  end
  local bag=ctex('Weight');if bag then ui:drawTextureScaled(bag,x1-10,py-46,92,92,f,c[1],c[2],c[3]) end
  local srv=ctex('Server');if srv then ui:drawTextureScaled(srv,x0-82,py-40,80,80,f,c[1],c[2],c[3]) end
  local e=1-(1-sp)^2;local bx=x0+(x1-x0-60)*e;local bob=anim and math.sin(age*14)*6 or 0
  local parcel=ctex('Parcel')
  if parcel then
   ui:drawTextureScaled(parcel,bx,py-58+bob,72,72,f,amber[1],amber[2],amber[3])
   if anim then for i=1,5 do ui:drawRect(bx-i*14,py-22+bob+((i*7+frame)%9)-4,6,2,(.6-i*.1)*f,amber[1],amber[2],amber[3]) end end
  end
  -- Progress and a scrolling packet log.
  local pw=math.min(520,r.w-120);local pbx=cx-pw/2;local pby=r.y+r.h*.72
  ui:drawRect(pbx,pby,pw,10,f,.03,.07,.05);ui:drawRect(pbx,pby,pw*sp,10,f,c[1],c[2],c[3]);ui:drawRectBorder(pbx,pby,pw,10,f,c[1],c[2],c[3])
  claimText(ui,math.floor(sp*100+.5)..'%',cx,pby+14,80,P.text,UIFont.Small,f)
  local n=anim and math.min(4,math.floor(age*3)) or 3
  for i=0,n-1 do
   local id=string.format('0x%04X',(math.floor(tr.t*1000)+i*977)%65536)
   claimText(ui,'> '..L('ClaimPacket','PACKET')..' '..id..' .......... OK',cx,pby+18+lh*(1.2+i),pw,P.muted,UIFont.Small,f*(.5+.5*(i+1)/math.max(1,n)))
  end
  local blink=not anim or math.floor(age*3)%2==0
  if blink then claimText(ui,L('ClaimWait','Please wait'),cx,r.y+r.h*.16+lh*3.6,r.w-60,P.muted,UIFont.Small,f) end
 else
  -- Delivered: thanks and a happy survivor.
  local a2=anim and math.min(1,(age-1.9)/.2) or 1
  local wink=anim and math.floor(age*4)%3==0
  local face=ctex(wink and 'Wink' or 'Smile')
  local bounce=anim and math.abs(math.sin((age-1.9)*7))*18 or 0
  local size=math.min(150,r.h*.30)
  if face then ui:drawTextureScaled(face,cx-size/2,cy-size*.95-bounce,size,size,a2*f,amber[1],amber[2],amber[3]) end
  claimText(ui,L('ClaimDone','DELIVERED!'),cx,cy+size*.15,r.w-60,P.accent,UIFont.Large,a2*f)
  claimText(ui,L('ClaimThanks','Thank you for using SURVIVOR NET'),cx,cy+size*.15+tm:MeasureStringY(UIFont.Large,'Ag')+8,r.w-60,P.text,UIFont.Medium,a2*f)
  if tr.title~='' then claimText(ui,tr.title..'  >  '..L('ClaimInventory','inventory'),cx,cy+size*.15+tm:MeasureStringY(UIFont.Large,'Ag')+tm:MeasureStringY(UIFont.Medium,'Ag')+16,r.w-80,amber,UIFont.Small,a2*f) end
  -- Confetti.
  if anim then
   for i=1,36 do
    local s=i*1.618;local x=r.x+((s*173)%1)*r.w;local y=r.y+(((age-1.9)*(.45+(i%5)*.12)+(s*0.37)%1)%1)*r.h
    local col=i%3==0 and amber or i%3==1 and c or P.text
    ui:drawRect(x+math.sin(age*6+i)*6,y,4,7,.8*f,col[1],col[2],col[3])
   end
  end
 end
end
-- v0.10.64: buying / selling, the claim scene for a trade. The item (its own icon) travels from the
-- trader to your backpack (buy) or from your backpack to her (sell); then PURCHASED! / SOLD!.
D.TRADE_TIME=2.6
function D.Trade(ui,info)
 local a=ui and ui._pda;if not a or type(info)~='table' or not (info.item or info.name) then return false end
 local TCl=PRPGE_TradersClient
 -- v0.10.88: mode 'gift' (a mail gift claimed: to your inventory, from the sender)
 -- v0.10.100: mode 'deliver' (a delivery job handed in: to the trader, then JOB COMPLETE!)
 a.trans={t=now(),kind='trade',mode=(info.mode=='sell' or info.mode=='gift' or info.mode=='deliver' or info.mode=='survivor') and info.mode or 'buy',mailed=info.mailed,tr=info.tr,item=info.item,qty=info.qty or 1,money=info.money or 0,
  from=info.from,voucher=info.voucher,pay=info.pay==true or nil,name=info.name or (TCl and TCl.ItemName and TCl.ItemName(info.item)) or tostring(info.item)}
 return true
end
local tradeTex={}
local function trTex(path) if tradeTex[path]==nil then tradeTex[path]=getTexture(path) or false end;return tradeTex[path] or nil end
function D.DrawTrade(ui,tr,age)
 local anim=D.Animated();local r={x=14,y=72,w=ui.width-28,h=ui.height-84}
 local tm=getTextManager();local lh=tm:MeasureStringY(UIFont.Small,'Ag')+2
 local c=P.phosphor;local amber={1,.75,.30};local k=age/D.TRADE_TIME
 local fadeIn=math.min(1,age/.15);local fadeOut=k>.92 and (1-(k-.92)/.08) or 1;local f=fadeIn*fadeOut
 ui:drawRect(r.x,r.y,r.w,r.h,.96*f,P.screen[1],P.screen[2],P.screen[3])
 local cx,cy=r.x+r.w/2,r.y+r.h/2;local frame=anim and math.floor(age*30) or 0
 local gift=tr.mode=='gift';local buy=tr.mode=='buy' or gift;local deliver=tr.mode=='deliver';local surv=tr.mode=='survivor';   -- v0.10.106: an item sent to a survivor
local TDd=PRPGE_TradersData;local t=TDd and TDd.Get and TDd.Get(tr.tr)
 local who=tr.from or (t and t.name) or ''
 local qty=(not gift and (tr.qty or 1)>1) and ('  x'..tr.qty) or ''
 local split=1.7
 local send=anim and age<split or (not anim and k<.5)
 -- Trader on the left, your backpack on the right.
 local x0,x1=r.x+r.w*.22,r.x+r.w*.78;local py=cy+10;local s=math.min(96,r.h*.22)
 if send then
  local sp=anim and math.min(1,age/(split-.1)) or .5
  local head=gift and (tr.pay and L('MailPaySending','RECEIVING YOUR REWARD...') or L('MailGiftSending','RECEIVING YOUR GIFT...')) or buy and L('TrTradeSendBuy','SENDING TO YOUR INVENTORY...') or deliver and (L('TrTradeSendDeliver','DELIVERING TO [NAME]...'):gsub('%[NAME%]',who)) or (L('TrTradeSendSell','SENDING TO [NAME]...'):gsub('%[NAME%]',who))
  local shown=anim and math.max(1,math.floor(#head*math.min(1,age*2.6))) or #head
  claimText(ui,D.Cut(head,shown),cx,r.y+r.h*.14,r.w-60,P.accent,UIFont.Medium,f)
  claimText(ui,tr.name..qty,cx,r.y+r.h*.14+lh*1.8,r.w-80,amber,UIFont.Medium,f)
  for x=x0,x1,14 do local on=anim and (((buy and (x-x0) or (x1-x))/14+frame)%4<1);ui:drawRect(x,py,6,3,on and 1 or .35,c[1],c[2],c[3]) end
  local face=trTex('media/ui/RPGSkillTreeExpanded/PRPGE_Trader_'..tostring(tr.tr)..'.png')
  if face then ui:drawTextureScaled(face,x0-s-10,py-s/2,s,s,f,1,1,1)
  elseif gift or surv then local pc=ctex('Mail');if pc then ui:drawTextureScaled(pc,x0-s-10,py-s/2,s,s,f,c[1],c[2],c[3]) end end
  local bag=ctex('Weight');if bag then ui:drawTextureScaled(bag,x1+10,py-s/2,s,s,f,c[1],c[2],c[3]) end
  claimText(ui,who,x0-s/2-10,py+s/2+4,r.w*.3,P.muted,UIFont.Small,f)
  claimText(ui,L('ClaimInventory','inventory'),x1+s/2+10,py+s/2+4,r.w*.3,P.muted,UIFont.Small,f)
  -- The item itself, flying along the link.
  local e=1-(1-sp)^2;local is=math.min(64,s*.7);local bx=buy and (x0+(x1-x0-is)*e) or (x1-is-(x1-x0-is)*e)
  local bob=anim and math.sin(age*14)*6 or 0
  local TCl=PRPGE_TradersClient;local icon=TCl and TCl.ItemIcon and TCl.ItemIcon(tr.item)
  -- v0.10.78: the travelling item has no box behind it
  if tr.voucher then icon=nil end
  if icon then TCl.DrawIcon(ui,icon,bx,py-is-10+bob,is,f) elseif tr.voucher and ctex('Voucher') then ui:drawTextureScaled(ctex('Voucher'),bx,py-is-10+bob,is,is,f,amber[1],amber[2],amber[3]) else   -- v0.10.79: crisp
  local parcel=ctex('Parcel');if parcel then ui:drawTextureScaled(parcel,bx,py-is-10+bob,is,is,f,amber[1],amber[2],amber[3]) end end
  if anim then for i=1,5 do local tx=buy and (bx-i*14) or (bx+is+i*14);ui:drawRect(tx,py-is/2-10+bob+((i*7+frame)%9)-4,6,2,(.6-i*.1)*f,amber[1],amber[2],amber[3]) end end
  local pw=math.min(520,r.w-120);local pbx=cx-pw/2;local pby=r.y+r.h*.74
  ui:drawRect(pbx,pby,pw,10,f,.03,.07,.05);ui:drawRect(pbx,pby,pw*sp,10,f,c[1],c[2],c[3]);ui:drawRectBorder(pbx,pby,pw,10,f,c[1],c[2],c[3])
  claimText(ui,math.floor(sp*100+.5)..'%',cx,pby+14,80,P.text,UIFont.Small,f)
 else
  -- Done: PURCHASED! / SOLD!, the item and the money.
  local a2=anim and math.min(1,(age-split)/.2) or 1
  local bounce=anim and math.abs(math.sin((age-split)*7))*14 or 0
  local is=math.min(110,r.h*.24)
  local TCl=PRPGE_TradersClient;local icon=TCl and TCl.ItemIcon and TCl.ItemIcon(tr.item)
  if tr.voucher then icon=nil;local vt=ctex('Voucher');if vt then ui:drawTextureScaled(vt,cx-is/2,cy-is*1.05-bounce,is,is,a2*f,amber[1],amber[2],amber[3]) end end
  if icon then TCl.DrawIcon(ui,icon,cx-is/2,cy-is*1.05-bounce,is,a2*f) end   -- v0.10.79: crisp
  claimText(ui,gift and (tr.pay and L('MailPayDone','REWARD RECEIVED!') or L('MailGiftDone','GIFT CLAIMED!')) or buy and L('TrTradeBought','PURCHASED!') or deliver and L('TrTradeDelivered','JOB COMPLETE!') or surv and L('MisItemSent','PACKAGE SENT') or L('TrTradeSold','SOLD!'),cx,cy+is*.05,r.w-60,P.accent,UIFont.Large,a2*f)
  local y2=cy+is*.05+tm:MeasureStringY(UIFont.Large,'Ag')+8
  claimText(ui,tr.name..qty..'  >  '..(buy and L('ClaimInventory','inventory') or who),cx,y2,r.w-80,amber,UIFont.Medium,a2*f)
  local money=(gift and '+$' or buy and '-$' or '+$')..tostring(tr.money or 0)
  if deliver and tr.mailed then money=(L('TrTradeByMail','+$[N] by mail'):gsub('%[N%]',tostring(tr.money or 0))) end
  if (not gift and not deliver and not surv) or (tr.money or 0)>0 then claimText(ui,money,cx,y2+tm:MeasureStringY(UIFont.Medium,'Ag')+6,r.w-80,(buy and not gift) and P.text or {.55,.95,.55},UIFont.Medium,a2*f) end
  if anim then
   for i=1,24 do
    local s2=i*1.618;local x=r.x+((s2*173)%1)*r.w;local y=r.y+(((age-split)*(.45+(i%5)*.12)+(s2*0.37)%1)%1)*r.h
    local col=i%3==0 and amber or i%3==1 and c or P.text
    ui:drawRect(x+math.sin(age*6+i)*6,y,4,7,.7*f,col[1],col[2],col[3])
   end
  end
 end
end
-- Mystery Box opened outside the PDA: the PDA opens and the box plays as one
-- of its pages. The reveal waits off screen (its timers paused) until then.
D.REVEAL_WAIT=4
function D.RevealAutoOpen()
 local R=RPG_RandomboxRevealUI;local w=R and R.instance
 if not w or not w.isVisible or not w:isVisible() or w._pdaDock then return end
 D.InstallRevealDock()
 local UI=D.UI;if not UI then return end
 local t=now()
 -- v0.10.49: the box result arrives while the opening action is still in the
 -- queue, so the first UI.open is refused. Keep trying for a few seconds
 -- (the reveal waits off screen, paused); then fall back to full screen.
 if not w._pdaAskAt then
  w._pdaAskAt=t
  local okA,Acc=pcall(require,'PRPGE_PDAAccess')
  w._pdaWaiting=not (okA and type(Acc)=='table' and Acc.Blocked('tree'))
 end
 if not w._pdaWaiting then return end
 local ui=UI.instance
 if ui and (ui._pdaRemoved or not ui._pda or ui._pda.phase=='closing') then ui=nil end
 if not ui and (not w._pdaTryAt or t-w._pdaTryAt>=.2) then
  w._pdaTryAt=t
  local ok,res=pcall(UI.open,getSpecificPlayer and getSpecificPlayer(0))
  if ok and res and res~=false and res._pda and res._pda.phase~='closing' then ui=res end
 end
 if not ui and t-w._pdaAskAt>D.REVEAL_WAIT then
  w._pdaWaiting=false;w._pdaParked=false
  if w._pdaKeepOrig~=nil then w.keepOnScreen=w._pdaKeepOrig;w._pdaKeepOrig=nil end
  w:setX(0);w:setY(0)
  return
 end
 -- Vanilla keepOnScreen would clamp the parking spot back on screen.
 if w._pdaKeepOrig==nil then w._pdaKeepOrig=w.keepOnScreen==true end
 w.keepOnScreen=false;w._pdaParked=true;w:setX(OFF);w:setY(OFF)
end
-- Drawn over everything: refresh band, vignette, boot/power-down sweep.
function D.Overlay(ui)
 local w,h=ui.width,ui.height;local t=now();local c=P.phosphor
 if tex.band and D.FX()==D.FX_FULL then
  local y=(t%7)/7*(h+160)-80
  ui:setStencilRect(0,0,w,h);ui:drawTextureScaled(tex.band,0,y,w,90,.045,c[1],c[2],c[3]);ui:clearStencilRect()
 end
 if tex.vignette then ui:drawTextureScaled(tex.vignette,0,0,w,h,.55,1,1,1) end
 local a=ui._pda;if not a then return end
 -- 1.0.11: the game paused - the screen dims and waits (no input until the game runs again)
 if D.Paused() then
  ui:drawRect(0,0,w,h,.55,0,0,0)
  local s=L('PDAPaused','The game is paused');local f=UIFont.Large;local tw=getTextManager():MeasureStringX(f,s)
  ui:drawText(s,(w-tw)/2,h/2-getTextManager():MeasureStringY(f,s)/2,c[1],c[2],c[3],1,f)
 end
 D.Effects(ui,t)
 D.DrawTransition(ui)
 -- CRT power-on: the picture opens from a bright centre line.
 local boot=a.phase=='opening' and 0 or a.bootAt and clamp((t-a.bootAt)/.42,0,1) or 1
 if a.phase=='closing' then boot=1-clamp((t-a.time)/.20,0,1) end
 if boot<1 then
  local e=1-(1-boot)^3;local open=h*e/2;local mid=h/2
  ui:drawRect(0,0,w,math.max(0,mid-open),1,0,0,0);ui:drawRect(0,mid+open,w,math.max(0,h-mid-open),1,0,0,0)
  local line=math.max(2,6*(1-e))
  ui:drawRect(w*(.5-.5*math.min(1,boot*3)),mid-line/2,w*math.min(1,boot*3),line,.9*(1-e*.7),c[1],c[2],c[3])
 end
end
-- Kept for callers of the older single-call body.
function D.Body(ui) D.Chassis(ui);D.Screen(ui) end
----------------------------------------------------------------------------
-- Installation: wraps the native tree's open/close/render/mouse handlers.
----------------------------------------------------------------------------
function D.Install(UI)
 if D.installed or type(UI)~='table' then return D.installed==true end
 D.installed=true;D.UI=UI
 local open=UI.open;D.close=UI.close
 UI.open=function(p)
  p=getSpecificPlayer and getSpecificPlayer(0) or p
  -- v0.10.55: immersive mode and no PDA carried: say so (the hotkey lands here too).
  if PRPGE_PDAMode and PRPGE_PDAMode.Immersive() and p and PRPGE_PDAMode.Status(p,true)~='ok' then
   if UI.instance then D.HardClose(UI.instance) end
   D.NoPDA(p,PRPGE_PDAMode.Status(p));return false
  end
  if not D.CanUse(p) then D.Refused('cannot use: '..tostring(D.why or '?'));D.Tell(p,'blocked');if UI.instance then D.HardClose(UI.instance) end;return false end
  if UI.instance then local why=D.Stuck(UI.instance);if why then D.Unstick(UI.instance,why) end end   -- 1.0.5: a stuck PDA is cleared first
  if UI.instance then if D._nextTab then D.Tab=D._nextTab;D._nextTab=nil end;return UI.instance end
  -- Do not cancel medicine/crafting/etc. to make room for a cosmetic animation.
  if p.getCharacterActions and not p:getCharacterActions():isEmpty() and D.OwnLeftover(p) then
   D.Refused('the PDA own reading action was left in the queue: cleared');pcall(ISTimedActionQueue.clear,p)   -- 1.0.9
  end
  -- 1.0.11 (Workshop reports: the PDA would not open again): our own hand actions never block it; with another action
  -- queued the first press says so and a second press within D.INSIST s stops it
  local H0=held();if H0 and H0.OnlyOurs and H0.OnlyOurs(p) then D.Refused('the PDA own hand actions were still queued: cleared');pcall(ISTimedActionQueue.clear,p) end
  if p.getCharacterActions and not p:getCharacterActions():isEmpty() then
   local t=now()
   if D._busyAt and t-D._busyAt<=D.INSIST then D._busyAt=nil;D.Refused('second press: the queue was cleared ('..D.QueueText(p)..')');pcall(ISTimedActionQueue.clear,p)
   elseif not D.Stalled(p) then D._busyAt=t;D.Refused('busy with an action');D.Refused('queue: '..D.QueueText(p));D.Tell(p,'busyagain');return false end
  end
  if p.getCharacterActions and not p:getCharacterActions():isEmpty() then
   if not D.Stalled(p) then D.Refused('busy with an action');D.Tell(p,'busy');return false end
   D.Refused('the first action made no progress for '..D.STALL..' s: queue cleared');pcall(ISTimedActionQueue.clear,p)   -- 1.0.8
  end
  open(p);local ui=UI.instance;if not ui then return false end
  if D._nextTab then D.Tab=D._nextTab;D._nextTab=nil
  else local s=D.Pref('starttab');if D.START_TABS[s] and D.TabShown(D.START_TABS[s]) then D.Tab=D.START_TABS[s] end end
  ui.keepOnScreen=false
  local x,y,w,h=D.Geometry();ui:setWidth(w);ui:setHeight(h);ui:setX(x);ui:setY(y)
  ui._pda={phase='opening',time=now(),y=y,offY=select(2,screen())+D.BEZEL.top+4,fx={}}
  ui:setY(ui._pda.offY)
  remember(ui);D.SavePrefs()
  -- v0.10.53: the Survivor PDA goes to the right hand first (queued before the PDA action).
  local H=held();if H and H.Equip then pcall(H.Equip,ui,p) end
  local ok=pcall(makeAction,ui)
  if not ok then D.HardClose(ui);return false end
  focus(ui)
  D.Sound('Open');D.Broadcast(true);return ui
 end
 UI.close=function(ui) D.Close(ui) end
 local render=UI.render
 UI.render=function(ui,...) ui._pdaDrawn=now();if D.Update(ui) then return render(ui,...) end end   -- 1.0.5: drawn time (D.Stuck)
 local down,up,move,moveOut,upOut=UI.onMouseDown,UI.onMouseUp,UI.onMouseMove,UI.onMouseMoveOutside,UI.onMouseUpOutside
 UI.onMouseDown=function(ui,x,y,...)
  if D.DockActive(ui) and ui._pda and ui._pda.phase=='ready' and D.KeepOpen(ui.player) then   -- 1.0.9
   if inside(x,y,ui._backRect) then D.Back(ui);return true end
   for _,r in ipairs(ui._tabRects or {}) do
    if inside(x,y,r) and r.id~='screen' then D.Back(ui);D.Tab=r.id;return true end
   end
   local c=ui.closeButton
   if c and inside(x,y,{x=c.x,y=c.y,w=c.width,h=c.height}) then D.Sound('Key');D.Close(ui);return true end
   for _,r in ipairs(D.Controls(ui)) do if inside(x,y,r) then ui._pda.pressed=r.id;D.Sound('Key');return true end end
   return true
  end
  if not D.Input(ui) then return true end
  local a=ui._pda
  if a then
   D.Touch(ui,x,y)
   for _,r in ipairs(D.Controls(ui)) do if inside(x,y,r) then a.pressed=r.id;D.Sound('Key');return true end end
   if inside(x,y,D.Grip(ui)) then D.Poll(ui,true);return true end
   if not ui._prestigeOpen and not ui._resetConfirm and D.DragZone(ui,x,y) then ui.isPanning=false;D.Poll(ui,true);return true end
   for _,r in ipairs(ui._controlRects or {}) do if inside(x,y,r) then D.Sound('Tap');break end end
  end
  return down(ui,x,y,...)
 end
 -- The element captures the mouse while open, so presses on the rubber frame
 -- (outside the screen rectangle) arrive here: they grab the whole device.
 local downOut=UI.onMouseDownOutside
 UI.onMouseDownOutside=function(ui,...)
  local a=ui._pda
  if a and D.Input(ui) then
   local x,y=getMouseX()-ui:getAbsoluteX(),getMouseY()-ui:getAbsoluteY()
   if inside(x,y,D.Device(ui)) and not inside(x,y,{x=0,y=0,w=ui.width,h=ui.height}) then D.Poll(ui,true);return true end
  end
  if downOut then return downOut(ui,...) end
 end
 local function dragMove(ui,dx,dy)
  local a=ui._pda
  if a and (a.drag or a.resize) then D.Poll(ui);return true end
  return false
 end
 UI.onMouseMove=function(ui,dx,dy,...)
  if dragMove(ui,dx,dy) then return true end
  if move then return move(ui,dx,dy,...) end
 end
 UI.onMouseMoveOutside=function(ui,dx,dy,...)
  if dragMove(ui,dx,dy) then return true end
  if moveOut then return moveOut(ui,dx,dy,...) end
 end
 UI.onMouseUp=function(ui,x,y,...)
  local a=ui._pda
  if a and a.pressed then
   local id=a.pressed;a.pressed=nil
   for _,r in ipairs(D.Controls(ui)) do
    if r.id==id and inside(x,y,r) then
     if id=='smaller' then D.Step(ui,-1) elseif id=='bigger' then D.Step(ui,1)
     else D.ResetPrefs();local nx,ny,nw,nh=D.Geometry();ui:setWidth(nw);ui:setHeight(nh);ui:setX(nx);ui:setY(ny);a.y=ny;remember(ui);D.SavePrefs() end
    end
   end
   return true
  end
  if a and (a.drag or a.resize) then endGesture(ui);return true end
  if not D.Input(ui) then return true end
  return up(ui,x,y,...)
 end
 UI.onMouseUpOutside=function(ui,...)
  local a=ui._pda
  if a then a.pressed=nil;endGesture(ui) end
  if upOut then return upOut(ui,...) end
 end
 local wheel=UI.onMouseWheel
 UI.onMouseWheel=function(ui,...) if D.Input(ui) then return wheel(ui,...) end;return true end
 -- Feedback for node presses: a green burst when a purchase is requested,
 -- a red flash and buzz when the node cannot be bought yet.
 local clicked=UI.onNodeClicked
 UI.onNodeClicked=function(ui,node,...)
  if not D.Input(ui) then return true end
  if ui._pda and node and node.id~='Start' then
   local owned=ui.nodeState and ui.nodeState[node.id]==true
   local can=not owned and ui.canUnlockNode and ui:canUnlockNode(node.id)
   local x,y,size=ui:getNodeScreenPos(node,0,0,ui.zoom)
   table.insert(ui._pda.fx,{kind=can and 'burst' or owned and 'owned' or 'deny',x=x,y=y,size=size,t=now()})
   if not can and not owned then D.Sound('Deny') end
  end
  return clicked(ui,node,...)
 end
 local function tick()
  local ui=UI.instance;if not ui then return end
  -- Update may finish the closing slide and remove the instance.
  if D.Update(ui) and UI.instance==ui then D.InstallRevealDock();D.DockTick(ui);D.Poll(ui);D.Heartbeat(ui) end
 end
 if Events.OnRenderTick then Events.OnRenderTick.Add(tick) end
 if Events.OnTick and not Events.OnRenderTick then Events.OnTick.Add(tick) end   -- Survivor PDA 1.0.7: once a frame (it ran on both)
 return true
end
-- The shared RPG window palette follows the danger colour too.
D.ThemeFollow(Skin,{'BG','CARD','EDGE','TEXT','MUTED','IVORY'})
Skin.Recolor=D.Recolor
if Events and Events.OnTick then require('PRPGE_Tick').Add(function() pcall(D.ThemeTick);pcall(D.RevealAutoOpen) end,1,'PDATheme') end
-- Remote PDA indicators (cheap: iterates only players currently using one).
if Events then
 if Events.OnServerCommand then Events.OnServerCommand.Add(D.Remote) end
 if Events.OnTick then require('PRPGE_Tick').Add(D.RemoteTick,30,'PDARemote') end
end
return D
