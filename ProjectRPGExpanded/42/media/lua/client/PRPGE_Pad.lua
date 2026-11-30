-- Survivor PDA 1.0.12 (user: gamepad support for the whole mod). The PDA pages, the skill tree, the docked RPG windows,
-- the admin console and the mod's own windows are drawn by hand and answer the mouse. This layer gives player 0's
-- controller a SELECTION that jumps between the clickable things of the frame (the pages' own hit lists, the windows'
-- buttons / tick boxes / lists / text fields, the tree's nodes) and presses them with the same mouse calls a click makes.
-- The game's gamepad code (ISUI/Gamepad/JoyPadSetup) sends the buttons to the FOCUSED element (focus:onJoypadDown,
-- focus:onJoypadDir*, with its own key repeat), so the layer holds the focus while a mod screen is open and gives it back.
-- Controls: left stick / D-pad select, A press, B back (overlay, docked page, bank view) or close, LB / RB tabs (admin
-- panel: sections), right stick scroll (skill tree: move the map), X / Y zoom the tree, L3 free pointer, View closes,
-- Start closes and opens the game menu. The Back-button wheel gets 'Survivor PDA' (and 'Admin panel' for an admin).
-- While it drives a screen: the character stands (setIgnoreInputsForDirection), aiming is ignored (ignoreAim), and
-- getMouseX / getMouseY / ISUIElement:getMouseX / getMouseY / isMouseOver answer the selection, so the pages' hover
-- and tooltips follow it. The triggers are never used: the game does not block attack / melee for a focused element.
-- Nothing runs without a controller on player 0 (one table read every few ticks).
if isServer and isServer() and not (isClient and isClient()) then return {} end
local P={}
P.DEAD=.24            -- stick dead zone
P.SPEED=1.15          -- free pointer: screen heights a second at full tilt
P.SCROLL_GAP=.11      -- right stick: seconds between wheel steps at full tilt (twice that near the dead zone)
P.PAN=1.0             -- skill tree: the map moves this many screen heights a second at full tilt
P.MARGIN=48           -- skill tree: a selected node is kept this far inside the map
P.TICK=4              -- the engagement check runs every N ticks
P.DOUBLE=450          -- two presses on one list row within this many ms = a double click
-- the mod's own windows a controller may meet outside the PDA (inside it they are its pages); class = their Type
P.WINDOWS={RPG_RandomboxRevealUI=true,RPG_RandomboxOddsUI=true,RPG_BoxAdminUI=true,RPGGeneEditingUI=true,RPGDimensionalVaultUI=true,
 PRPGE_SettingsPanel=true,PRPGE_TraderPoolUI=true,RPG_WorldDangerPanel=true,RPG_ItemInfoPanel=true,PRPGE_DangerDetails=true}
-- the lists of clickable spots each PDA tab keeps on the PDA (read after the page drew them, so they are this frame's)
P.TAB_LISTS={home={'_homeBank','_homeTr','_homeTurn','_rankArrows','_rankPills'},settings={'_settingsHits'},contacts={'_mailHits'},
 traders={'_trHits'},bank={'_bkHits'},ops={'_opHits'}}
P.engaged=false;P.ptr=false;P.free=false;P.x=0;P.y=0;P.list={};P.cur=nil
local function now() return getTimestampMs and getTimestampMs() or 0 end
local function clamp(v,a,b) if v<a then return a end;if v>b then return b end;return v end
local function inside(x,y,r) return r~=nil and x>=r.x and y>=r.y and x<r.x+r.w and y<r.y+r.h end
local function T(k,f) local key='UI_PRPGE_'..k;local s=getText and getText(key);if s==nil or s==key then return f end;return s end
local function vis(o)
 if type(o)~='table' or not o.isVisible then return false end
 local ok,v=pcall(o.isVisible,o);return ok and v==true
end
local function ax(o) local ok,v=pcall(o.getAbsoluteX,o);if ok and v then return v end;return o.x or 0 end
local function ay(o) local ok,v=pcall(o.getAbsoluteY,o);if ok and v then return v end;return o.y or 0 end
local function screen() local c=getCore();return c:getScreenWidth(),c:getScreenHeight() end
local function pda() local ok,D=pcall(require,'PRPGE_PDA');return ok and type(D)=='table' and D or nil end
local function sound(n) local D=pda();if D and D.Sound then pcall(D.Sound,n) end end
local function isA(o,cls)
 if type(o)~='table' or type(cls)~='table' then return false end
 local m=getmetatable(o);local n=0
 while m and n<12 do if m==cls then return true end;m=getmetatable(m);n=n+1 end
 return false
end
----------------------------------------------------------------------------
-- The controller of player 0 (nil = keyboard and mouse).
----------------------------------------------------------------------------
function P.Joy()
 if not JoypadState or not JoypadState.players then return nil end
 local j=JoypadState.players[1];if not j then return nil end
 local p=getSpecificPlayer and getSpecificPlayer(0);if not p then return nil end
 local ok,b=pcall(function() return p:getJoypadBind() end)
 if not ok or b==nil or b<0 then return nil end
 return j,p
end
local function axis(f,id)
 if f==nil or id==nil or id<0 then return 0 end
 local ok,v=pcall(f,id);v=ok and tonumber(v) or 0
 if math.abs(v)<P.DEAD then return 0 end
 local s=(math.abs(v)-P.DEAD)/(1-P.DEAD);if v<0 then return -s end;return s
end
----------------------------------------------------------------------------
-- What the controller drives: the admin panel, the PDA, or one of the mod's windows (never while the game's on-screen
-- keyboard is up: it has the focus).
----------------------------------------------------------------------------
function P.PDA()
 local U=RPGSkillTreeUI;local ui=U and U.instance
 -- from its first frame (sliding in): the stick never walks the survivor while the PDA comes up
 if ui and ui._pda and (ui._pda.phase=='ready' or ui._pda.phase=='opening') and vis(ui) then return ui end
end
function P.Admin()
 local ok,A=pcall(require,'PRPGE_AdminConsole')
 local w=ok and type(A)=='table' and A.instance
 if w and vis(w) then return w,A end
end
function P.Window()
 local D=pda();if not D or type(D.DOCK)~='table' then return nil end
 for i=#D.DOCK,1,-1 do
  local e=D.DOCK[i];local w
  if e.get then local ok,v=pcall(e.get);w=ok and v or nil
  else local ok,M=pcall(require,e.mod);w=ok and type(M)=='table' and M.instance or nil end
  if w and vis(w) and P.WINDOWS[w.Type or ''] and w.javaObject then return w end
 end
end
function P.OSK() return OnScreenKeyboard~=nil and type(OnScreenKeyboard.IsVisible)=='function' and OnScreenKeyboard.IsVisible()==true end
function P.Surface()
 local w,A=P.Admin();if w then return 'admin',w,A end
 local ui=P.PDA();if ui then return 'pda',ui end
 w=P.Window();if w then return 'window',w end
 return nil
end
----------------------------------------------------------------------------
-- Targets: {x,y,w,h} on the screen + how to press it (kind) + a key that stays the same between frames.
----------------------------------------------------------------------------
local function add(list,ox,oy,r,kind,extra)
 if type(r)~='table' then return nil end
 local x,y,w,h=tonumber(r.x),tonumber(r.y),tonumber(r.w or r.width),tonumber(r.h or r.height)
 if not x or not y or not w or not h or w<2 or h<2 then return nil end
 local t={x=ox+x,y=oy+y,w=w,h=h,kind=kind or 'hit'}
 if extra then for k,v in pairs(extra) do t[k]=v end end
 list[#list+1]=t;return t
end
-- the children of a window (the game's own buttons, tick boxes, combo boxes, text fields and list rows)
local function walk(o,list,depth)
 if depth>7 or type(o.children)~='table' then return end
 for _,c in pairs(o.children) do
  if vis(c) and not c._pdaParked then
   local cx,cy,ty=ax(c),ay(c),c.Type or ''
   if ty=='ISButton' or (ISButton and isA(c,ISButton)) then
    if c.enable~=false and c.onclick then add(list,cx,cy,{x=0,y=0,w=c.width,h=c.height},'button',{obj=c,key=c}) end
   elseif ty=='ISTickBox' or (ISTickBox and isA(c,ISTickBox)) then
    local ih=(c.itemHgt or 20)+(UI_BORDER_SPACING or 0)
    for i=1,#(c.options or {}) do add(list,cx,cy,{x=0,y=(i-1)*ih,w=c.width,h=c.itemHgt or 20},'tick',{obj=c,i=i,key=tostring(c)..':'..i}) end
   elseif ty=='ISComboBox' or (ISComboBox and isA(c,ISComboBox)) then
    add(list,cx,cy,{x=0,y=0,w=c.width,h=c.height},'combo',{obj=c,key=c})
   elseif ty=='ISTextEntryBox' or (ISTextEntryBox and isA(c,ISTextEntryBox)) then
    add(list,cx,cy,{x=0,y=0,w=c.width,h=c.height},'field',{obj=c,key=c})
   elseif ty=='ISScrollingListBox' or (ISScrollingListBox and isA(c,ISScrollingListBox)) then
    local ys=0;pcall(function() ys=c:getYScroll() end);local y0=0
    for i,item in ipairs(c.items or {}) do
     local h=item.height or c.itemheight or 20
     local top=y0+ys
     if top+h>0 and top<c.height then add(list,cx,cy,{x=0,y=math.max(0,top),w=c.width-(c.vscroll and 14 or 0),h=math.min(h,c.height-math.max(0,top))},'list',{obj=c,i=i,key=tostring(c)..':'..i,row=top+h/2}) end
     y0=y0+h
    end
   end
   walk(c,list,depth+1)
  end
 end
end
-- windows that draw their own keys (no children): their rectangles
P.ADAPT={}
P.ADAPT.RPG_RandomboxRevealUI=function(w,list,ox,oy)
 if not w.buttonRects or not w.cx then return end
 local ok,a,b,c,d,e,f,g,h=pcall(w.buttonRects,w);if not ok then return end
 add(list,ox,oy,{x=e,y=f,w=g,h=h},'hit',{root=w,key='reveal:main'})
 add(list,ox,oy,{x=a,y=b,w=c,h=d},'hit',{root=w,key='reveal:close'})
end
local function window(w,list)
 local ox,oy=ax(w),ay(w)
 local f=P.ADAPT[w.Type or ''];if f then pcall(f,w,list,ox,oy) end
 walk(w,list,0)
end
-- the PDA's text fields (top-level boxes the pages place over the PDA every frame)
local function pdaFields(list)
 for _,name in ipairs({'PRPGE_PDAContacts','PRPGE_PDABank'}) do
  local ok,M=pcall(require,name)
  if ok and type(M)=='table' and type(M.fields)=='table' then
   for id,e in pairs(M.fields) do
    if vis(e) and now()-(e._placedAt or -1000)<=250 then add(list,ax(e),ay(e),{x=0,y=0,w=e.width,h=e.height},'field',{obj=e,key=e}) end
   end
  end
 end
end
local function entries(v,fn)
 if type(v)~='table' then return end
 if v.x and v.w then fn(v);return end
 if v.r and v.r.x then fn(v);return end
 for _,e in pairs(v) do if type(e)=='table' then fn(e) end end
end
function P.TargetsPDA(ui,list)
 local D=pda();local ox,oy=ax(ui),ay(ui)
 local function head(r,key) local t=add(list,ox,oy,r,'hit',{root=ui,key=key,head=true});return t end
 for _,r in ipairs(ui._tabRects or {}) do if r.id~='screen' then head(r,'tab:'..tostring(r.id)) end end
 for _,r in ipairs(ui._controlRects or {}) do
  local b=r.button
  if b==ui.closeButton then head(r,'close') else add(list,ox,oy,r,'hit',{root=ui,key='ctl:'..tostring(b and (b.title or b.ID) or r.y)}) end
 end
 if D and D.DockActive and D.DockActive(ui) then
  if ui._backRect then head(ui._backRect,'back') end
  local n0=#list;local w=ui._pdaTop;if w and vis(w) and not w._pdaParked then window(w,list) end
  list.own=#list-n0   -- what the page's window gave (0: it draws its own keys)
  return 'dock'
 end
 local tab=D and D.Tab or 'home'
 if ui._prestigeOpen then
  for _,r in ipairs(ui._prestigeRects or {}) do if r.enabled then add(list,ox,oy,r,'hit',{root=ui,key='pr:'..tostring(r.action or r.id or r.y)}) end end
  return 'overlay'
 end
 if ui._resetConfirm then
  for i,r in ipairs(ui._resetChoices or {}) do add(list,ox,oy,r,'hit',{root=ui,key='reset:'..i}) end
  return 'overlay'
 end
 local A=nil;pcall(function() A=require('PRPGE_PDAAccess') end)
 if A and A.Blocked and A.Blocked(tab) then return 'page' end
 if tab=='tree' then
  local m=ui._layout and ui._layout.map
  for _,node in ipairs(ui.nodes or {}) do
   if (node.tex or ui.startNodeTex) and node.id then
    local ok,nx,ny,size=pcall(ui.getNodeScreenPos,ui,node,0,0,ui.zoom)
    if ok and nx then
     local s=math.max(14,(size or 20)*.8)
     add(list,ox,oy,{x=nx-s/2,y=ny-s/2,w=s,h=s},'node',{root=ui,key='node:'..node.id,node=node,map=m})
    end
   end
  end
  for i,r in ipairs(ui._classNameplates or {}) do add(list,ox,oy,r,'hit',{root=ui,key='plate:'..tostring(r.code or i)}) end
  for _,r in ipairs(ui._effectHits or {}) do
   local ev=ui._effectsViewport
   if r.row and r.row.header and (not ev or (r.y>=ev.y and r.y+r.h<=ev.y+ev.h+2)) then add(list,ox,oy,r,'hit',{root=ui,key='fx:'..tostring(r.row.key)}) end
  end
  return 'tree'
 end
 local top,bot=ui._clipTop or 0,ui._clipBot or ui.height
 local function page(e,i,name)
  local r=e.r or e
  if r.y and r.h and r.y+r.h/2>=top and r.y+r.h/2<=bot then add(list,ox,oy,r,'hit',{root=ui,key=e.key or e.id or e.row or e.label,i=name..i}) end
 end
 local skip=tab=='bank' and P.RouletteRect() or nil
 for _,name in ipairs(P.TAB_LISTS[tab] or {}) do
  local v=ui[name];local n=0
  entries(v,function(e)
   n=n+1;local r=e.r or e
   if not (skip and r.x==skip.x and r.y==skip.y and r.w==skip.w and r.h==skip.h) then page(e,n,name) end
  end)
 end
 if skip then P.RouletteSpots(ui,list,ox,oy,top,bot) end
 pdaFields(list)
 return 'page'
end
-- the roulette table is one click area that bets where the mouse is: while bets are open each straight number, the
-- zero, the dozens, the columns and the outside bets are targets of their own (splits / corners: the free pointer)
local function roulette()
 local okC,CZ=pcall(require,'PRPGE_PDACasino');if not okC or type(CZ)~='table' then return nil end
 local B=PRPGE_PDABank;if not B or B.view~='casino' or CZ.game~='roulette' then return nil end
 local Q=CZ.RouletteState;if type(Q)~='table' or type(Q.g)~='table' or not Q.view or Q.view.phase~='bet' then return nil end
 return Q.g,CZ
end
function P.RouletteRect()
 local g=roulette();if not g then return nil end
 return {x=g.x-g.zw,y=g.y,w=g.zw+g.cw*13,h=g.ch*3+g.oh*2}
end
function P.RouletteSpots(ui,list,ox,oy,top,bot)
 local g,CZ=roulette();if not g or not CZ.RouletteSpot then return end
 local function spot(key,w,h)
  local ok,x,y=pcall(CZ.RouletteSpot,g,key)
  if ok and x and y>=top and y<=bot then add(list,ox,oy,{x=x-w/2,y=y-h/2,w=w,h=h},'hit',{root=ui,key='rl:'..key}) end
 end
 spot('s:0',g.zw*.8,g.ch*2.6)
 for n=1,36 do spot('s:'..n,g.cw*.78,g.ch*.78) end
 for c=1,3 do spot('col:'..c,g.cw*.78,g.ch*.78) end
 for d=1,3 do spot('d:'..d,g.cw*3.6,g.oh*.78) end
 for _,k in ipairs({'low','even','red','black','odd','high'}) do spot(k,g.cw*1.8,g.oh*.78) end
end
function P.TargetsAdmin(w,list)
 local ox,oy=ax(w),ay(w)
 for i,h in ipairs(w.hits or {}) do add(list,ox,oy,h.r,'hit',{root=w,key=h.key,head=(h.r and h.r.y or 0)<(w.top or 92)-10}) end
 for _,e in pairs(w.fields or {}) do if vis(e) then add(list,ax(e),ay(e),{x=0,y=0,w=e.width,h=e.height},'field',{obj=e,key=e}) end end
end
function P.Targets(kind,root)
 local list={}
 local mode=kind
 if kind=='pda' then mode=P.TargetsPDA(root,list)
 elseif kind=='admin' then P.TargetsAdmin(root,list)
 elseif kind=='window' then window(root,list) end
 return list,mode
end
----------------------------------------------------------------------------
-- Moving the selection: the nearest target in the pressed direction (gap along it + 2.5 x the miss across it).
----------------------------------------------------------------------------
local function gap(a1,a2,b1,b2) if b2<a1 then return a1-b2 elseif b1>a2 then return b1-a2 end;return 0 end
function P.Pick(list,cur,dx,dy)
 if not cur then return nil end
 local cx,cy=cur.x+cur.w/2,cur.y+cur.h/2
 local best,bs
 for _,t in ipairs(list) do
  if t~=cur then
   local tx,ty=t.x+t.w/2,t.y+t.h/2
   local along,across,off
   if dx~=0 then
    along=dx>0 and (t.x-(cur.x+cur.w)) or (cur.x-(t.x+t.w));across=gap(cur.y,cur.y+cur.h,t.y,t.y+t.h);off=math.abs(ty-cy)
    if dx>0 and tx<=cx+1 or dx<0 and tx>=cx-1 then along=nil end
   else
    along=dy>0 and (t.y-(cur.y+cur.h)) or (cur.y-(t.y+t.h));across=gap(cur.x,cur.x+cur.w,t.x,t.x+t.w);off=math.abs(tx-cx)
    if dy>0 and ty<=cy+1 or dy<0 and ty>=cy-1 then along=nil end
   end
   if along then
    local s=math.max(0,along)+across*2.5+off*.04
    if not bs or s<bs then best,bs=t,s end
   end
  end
 end
 return best
end
-- the first target to select on a new screen: the content's top-left one (header keys only when nothing else)
function P.First(list)
 local best,bs
 for pass=1,2 do
  for _,t in ipairs(list) do
   if pass==2 or not t.head then local s=t.y*4+t.x;if not bs or s<bs then best,bs=t,s end end
  end
  if best then return best end
 end
end
-- this frame's target for the selection kept from the last one (same key, else the nearest)
function P.Resolve(list,cur)
 if not cur then return nil end
 if cur.key~=nil then for _,t in ipairs(list) do if t.key==cur.key and (cur.i==nil or t.i==nil or t.i==cur.i or t.kind~='hit') then return t end end end
 local cx,cy=cur.x+cur.w/2,cur.y+cur.h/2;local best,bd
 for _,t in ipairs(list) do
  local d=math.abs(t.x+t.w/2-cx)+math.abs(t.y+t.h/2-cy)
  if d<=90 and (not bd or d<bd) then best,bd=t,d end
 end
 return best
end
----------------------------------------------------------------------------
-- Mouse questions answered by the selection while the controller drives a screen.
----------------------------------------------------------------------------
P.origMX,P.origMY=getMouseX,getMouseY
function P.InstallMouse()
 if P.mouseOn then return end;P.mouseOn=true
 local mx,my=P.origMX,P.origMY
 if mx~=nil then getMouseX=function(...) if P.ptr then return math.floor(P.x+.5) end;return mx(...) end end
 if my~=nil then getMouseY=function(...) if P.ptr then return math.floor(P.y+.5) end;return my(...) end end
 if ISUIElement then
  local ex,ey,eo=ISUIElement.getMouseX,ISUIElement.getMouseY,ISUIElement.isMouseOver
  if ex then ISUIElement.getMouseX=function(self,...) if P.ptr then return P.x-ax(self) end;return ex(self,...) end end
  if ey then ISUIElement.getMouseY=function(self,...) if P.ptr then return P.y-ay(self) end;return ey(self,...) end end
  if eo then ISUIElement.isMouseOver=function(self,...)
   if P.ptr then local x,y=ax(self),ay(self);return P.x>=x and P.y>=y and P.x<x+(self.width or 0) and P.y<y+(self.height or 0) end
   return eo(self,...)
  end end
 end
end
----------------------------------------------------------------------------
-- Pressing: the same calls a mouse click makes, at the target's centre.
----------------------------------------------------------------------------
local lastRow={}
local function click(root,x,y)
 local lx,ly=x-ax(root),y-ay(root)
 if root.onMouseDown then pcall(root.onMouseDown,root,lx,ly) end
 if root.onMouseUp then pcall(root.onMouseUp,root,lx,ly) end
end
function P.Type(e,j)
 if not e or not OnScreenKeyboard or type(OnScreenKeyboard.Show)~='function' then return false end
 if e.isEditable and not e:isEditable() then return false end
 if P.OSK() then return false end
 local ok,osk=pcall(OnScreenKeyboard.Show,0,e,j)
 if ok and osk then osk.prevFocus=P.layer;if j then j.focus=osk end;return true end
 return false
end
-- a node of the tree outside the map is brought inside first (the map moves), then pressed where it is now
function P.Bring(t)
 local ui=t.root;local m=t.map;if not ui or not m or not t.node then return t.x+t.w/2,t.y+t.h/2 end
 local ox,oy=ax(ui),ay(ui);local lx,ly=t.x+t.w/2-ox,t.y+t.h/2-oy
 local tx=clamp(lx,m.x+P.MARGIN,m.x+m.w-P.MARGIN);local ty=clamp(ly,m.y+P.MARGIN,m.y+m.h-P.MARGIN)
 if tx~=lx or ty~=ly then ui.panX=(ui.panX or 0)+(tx-lx);ui.panY=(ui.panY or 0)+(ty-ly) end
 local ok,nx,ny=pcall(ui.getNodeScreenPos,ui,t.node,0,0,ui.zoom)
 if ok and nx then return ox+nx,oy+ny end;return ox+tx,oy+ty
end
function P.Press(t,j)
 if not t then return false end
 local cx,cy=t.x+t.w/2,t.y+t.h/2
 if t.kind=='node' then cx,cy=P.Bring(t) end
 P.x,P.y=cx,cy
 local k=t.kind
 if k=='button' then local b=t.obj;if b.enable~=false and b.forceClick then pcall(b.forceClick,b) end
 elseif k=='tick' then local b=t.obj;b.joypadIndex=t.i;if b.forceClick then pcall(b.forceClick,b) end
 elseif k=='combo' then
  local c=t.obj;local n=#(c.options or {})
  if n>0 and not c.disabled then
   local s=(tonumber(c.selected) or 1)+1;if s>n then s=1 end;c.selected=s
   if c.onChange then pcall(c.onChange,c.target,c,c.onChangeArgs and c.onChangeArgs[1],c.onChangeArgs and c.onChangeArgs[2]) end
   sound('Key')
  end
 elseif k=='field' then P.Type(t.obj,j)
 elseif k=='list' then
  local l=t.obj;local lx,ly=cx-ax(l),cy-ay(l);local at=now()
  if l.onMouseDown then pcall(l.onMouseDown,l,lx,ly) end
  if l.onMouseUp then pcall(l.onMouseUp,l,lx,ly) end
  if lastRow.key==t.key and at-lastRow.at<=P.DOUBLE and l.onMouseDoubleClick then pcall(l.onMouseDoubleClick,l,lx,ly);lastRow={} else lastRow={key=t.key,at=at} end
 elseif t.root then click(t.root,cx,cy) end
 return true
end
-- the free pointer presses whatever is under it: the deepest child of the top surface, else the surface itself
local function deepest(o,x,y,depth)
 if depth>8 or type(o.children)~='table' then return nil end
 local best
 for _,c in pairs(o.children) do
  if vis(c) and not c._pdaParked then
   local cx,cy=ax(c),ay(c)
   if x>=cx and y>=cy and x<cx+(c.width or 0) and y<cy+(c.height or 0) then
    best=deepest(c,x,y,depth+1) or c
   end
  end
 end
 return best
end
function P.PressAt(kind,root,x,y,j)
 for _,t in ipairs(P.list) do
  if (t.kind=='field' or t.kind=='button' or t.kind=='tick' or t.kind=='combo') and inside(x,y,t) then return P.Press(t,j) end
 end
 local roots={}
 if kind=='pda' and root._pdaTop and vis(root._pdaTop) and not root._pdaTop._pdaParked then roots[#roots+1]=root._pdaTop end
 roots[#roots+1]=root
 for _,r in ipairs(roots) do
  local rx,ry=ax(r),ay(r)
  if x>=rx and y>=ry and x<rx+r.width and y<ry+r.height or r==root then
   local c=deepest(r,x,y,0)
   if c and c.forceClick and (c.Type=='ISButton' or (ISButton and isA(c,ISButton))) then if c.enable~=false then pcall(c.forceClick,c) end;return true end
   click(c or r,x,y);return true
  end
 end
 return false
end
-- the mouse wheel at a point: the deepest element under it that takes it, then its parents, then the surface
function P.Wheel(kind,root,d)
 local x,y=P.x,P.y
 local chain={}
 local r=root
 if kind=='pda' and root._pdaTop and vis(root._pdaTop) and not root._pdaTop._pdaParked then r=root._pdaTop end
 local c=deepest(r,x,y,0)
 while c and c~=r do chain[#chain+1]=c;c=c.parent end
 chain[#chain+1]=r;if r~=root then chain[#chain+1]=root end
 for _,e in ipairs(chain) do
  if e.onMouseWheel then local ok,v=pcall(e.onMouseWheel,e,d);if ok and v==true then return true end end
 end
 return false
end
----------------------------------------------------------------------------
-- Moving: lists and pages scroll first when the selection reaches their edge.
----------------------------------------------------------------------------
local function listAt(ui,t)
 if type(ui._lists)~='table' or not t then return nil end
 local lx,ly=t.x+t.w/2-ax(ui),t.y+t.h/2-ay(ui)
 for id,a in pairs(ui._lists) do if (a.max or 0)>0 and inside(lx,ly,a) then return id,a end end
end
function P.Move(dx,dy)
 local kind,root=P.kind,P.root;if not kind then return end
 if P.free or P.auto then return end
 local cur=P.cur
 if not cur then P.cur=P.First(P.list);if P.cur then sound('Tap') end;return end
 local nxt=P.Pick(P.list,cur,dx,dy)
 if kind=='pda' and dy~=0 then
  -- a Dossier / forge / ops list under the selection scrolls before the selection leaves it
  local id,a=listAt(root,cur)
  if id then
   local off=(root._listScroll and root._listScroll[id]) or 0
   local leaving=not nxt or not inside(nxt.x+nxt.w/2-ax(root),nxt.y+nxt.h/2-ay(root),a)
   if leaving and ((dy>0 and off<a.max) or (dy<0 and off>0)) then root._listScroll[id]=clamp(off+dy,0,a.max);P.pend={dx=dx,dy=dy,at=now()};return end
  end
  -- the page itself
  if not nxt and (root._pageMax or 0)>0 then
   local D=pda();local tab=D and D.Tab
   if tab and tab~='tree' and root._scroll then
    local s=root._scroll[tab] or 0
    if (dy>0 and s<root._pageMax) or (dy<0 and s>0) then root._scroll[tab]=clamp(s+dy*80,0,root._pageMax);P.pend={dx=dx,dy=dy,at=now()};return end
   end
  end
 end
 if not nxt and dy~=0 then
  -- a window's own scrolling list: one wheel step, then the next row
  if cur.kind=='list' and cur.obj and cur.obj.onMouseWheel then pcall(cur.obj.onMouseWheel,cur.obj,dy);P.pend={dx=dx,dy=dy,at=now()};return end
  if kind=='admin' and P.Wheel(kind,root,dy) then P.pend={dx=dx,dy=dy,at=now()};return end
 end
 if nxt then P.cur=nxt;P.pend=nil;sound('Tap') end
end
----------------------------------------------------------------------------
-- Buttons.
----------------------------------------------------------------------------
-- B: one step back - an overlay, a docked page, the casino game / bank view; else the screen closes
function P.Back()
 local kind,root=P.kind,P.root
 if kind=='admin' then local _,A=P.Admin();if A and A.Close then A.Close() end;sound('Key');return end
 if kind=='window' then P.CloseWindow(root);sound('Key');return end
 if kind~='pda' then return end
 local D=pda();local ui=root
 if ui._prestigeOpen then ui._prestigeOpen=false;ui._prestigeMode=nil;ui._prestigeStep=nil;sound('Key');return end
 if ui._resetConfirm then ui._resetConfirm=false;sound('Key');return end
 if D and D.DockActive and D.DockActive(ui) then D.Back(ui);P.cur=nil;return end
 if D and D.Tab=='bank' then
  local okC,CZ=pcall(require,'PRPGE_PDACasino');local B=PRPGE_PDABank
  if B and B.view=='casino' and okC and type(CZ)=='table' and CZ.game and CZ.game~='lobby' then CZ.game='lobby';sound('Key');P.cur=nil;return end
  if B and B.view and B.view~='account' then B.view='account';sound('Key');P.cur=nil;return end
 end
 P.Close()
end
-- a mod window closes with its own close (the panel's inherited close() only hides it, and its module would keep the
-- hidden one for good - as the PDA's BACK key does)
function P.CloseWindow(w)
 local closed=false
 for _,n in ipairs({'onCloseX','close','onClose'}) do
  local f=w[n];local inh=n=='close' and ((ISPanel and f==ISPanel.close) or (ISCollapsableWindow and f==ISCollapsableWindow.close))
  if not closed and type(f)=='function' and not inh then closed=pcall(f,w) end
 end
 if not closed or vis(w) then pcall(function() w:setVisible(false) end);pcall(function() w:removeFromUIManager() end) end
 local D=pda()
 for _,e in ipairs(D and D.DOCK or {}) do
  if e.mod then local ok,M=pcall(require,e.mod);if ok and type(M)=='table' and M.instance==w then M.instance=nil end
  elseif e.get and e.forget then local ok,v=pcall(e.get);if ok and v==w then pcall(e.forget) end end
 end
end
function P.Close()
 local kind,root=P.kind,P.root
 if kind=='admin' then local _,A=P.Admin();if A and A.Close then A.Close() end;return end
 if kind=='pda' then local D=pda();if D and D.Close then D.Close(root) elseif root.close then root:close() end;return end
 if kind=='window' then P.Back() end
end
-- LB / RB: the PDA tabs (the docked page goes back first), the admin panel's sections
function P.Tab(dir)
 local kind,root=P.kind,P.root
 if kind=='admin' then
  local _,A=P.Admin();local secs=A and A.Sections and A.Sections() or {}
  local n=#secs;if n==0 then return end
  local at=1;for i,s in ipairs(secs) do if s==root.sec then at=i end end
  at=at+dir;if at<1 then at=n elseif at>n then at=1 end
  root:go(secs[at]);sound('Key');P.cur=nil;return
 end
 if kind~='pda' then return end
 local D=pda();local tabs={}
 for _,r in ipairs(root._tabRects or {}) do if r.id~='screen' then tabs[#tabs+1]=r end end
 local n=#tabs;if n==0 then return end
 local at=0;for i,r in ipairs(tabs) do if D and r.id==D.Tab then at=i end end
 at=at+dir;if at<1 then at=n elseif at>n then at=1 end
 local r=tabs[at];click(root,ax(root)+r.x+r.w/2,ay(root)+r.y+r.h/2)
 P.cur=nil;P.fresh=true
end
-- X / Y in the tree: one wheel step at the selection (zooms around it)
function P.Zoom(d)
 if P.kind~='pda' or P.mode~='tree' then return end
 local ui=P.root;local m=ui._layout and ui._layout.map;if not m then return end
 local ox,oy=ax(ui),ay(ui);P.x,P.y=ox+m.x+m.w/2,oy+m.y+m.h/2
 local c=P.cur;if c and inside(c.x+c.w/2-ox,c.y+c.h/2-oy,m) then P.x,P.y=c.x+c.w/2,c.y+c.h/2 end
 P.ptr=true
 if ui.onMouseWheel then pcall(ui.onMouseWheel,ui,d) end
end
function P.Button(b,j)
 if not Joypad then return end
 if b==Joypad.AButton then
  if P.free or P.auto then P.PressAt(P.kind,P.root,P.x,P.y,j) else P.Press(P.cur,j) end
 elseif b==Joypad.BButton then P.Back()
 elseif b==Joypad.LBumper then P.Tab(-1)
 elseif b==Joypad.RBumper then P.Tab(1)
 elseif b==Joypad.XButton then P.Zoom(1)
 elseif b==Joypad.YButton then P.Zoom(-1)
 elseif b==Joypad.LStickButton then
  P.free=not P.free;sound('Key')
  if not P.free then P.cur=P.Resolve(P.list,{x=P.x-1,y=P.y-1,w=2,h=2}) or P.First(P.list) end
 elseif b==Joypad.Back then P.Close()
 elseif b==Joypad.Start then
  P.Close();P.Release()
  local c=j and j.controller;if c and c.onPauseButtonPressed then pcall(c.onPauseButtonPressed,c) end
 end
end
----------------------------------------------------------------------------
-- The layer: holds the focus, draws the selection, the pointer and the button hints.
----------------------------------------------------------------------------
local Layer=ISUIElement and ISUIElement:derive('PRPGE_PadLayer')
if Layer then
 function Layer:new()
  local o=ISUIElement.new(self,0,0,1,1);o.ignoreAim=true;o.disableJoypadNavigation=true;o.anchorLeft=true;o.anchorTop=true
  return o
 end
 function Layer:onJoypadDown(button,joypadData) P.Button(button,joypadData) end
 function Layer:onJoypadDirUp(j) P.Move(0,-1) end
 function Layer:onJoypadDirDown(j) P.Move(0,1) end
 function Layer:onJoypadDirLeft(j) P.Move(-1,0) end
 function Layer:onJoypadDirRight(j) P.Move(1,0) end
 function Layer:onJoypadButtonReleased() end
 function Layer:getJoypadNavigateStartDelay() return 1e9 end
 function Layer:onMouseDown() return false end
 function Layer:prerender() local ok,err=pcall(P.Frame);if not ok and not P.err then P.err=true;print('[Survivor PDA] gamepad: '..tostring(err)) end end
 function Layer:render() pcall(P.Draw,self) end
end
P.Layer=Layer
-- the hints under the screen: {button texture, text}
function P.Hints()
 local J=Joypad and Joypad.Texture or {};local h={}
 local function a(tex,txt) if tex then h[#h+1]={tex,txt} end end
 if P.free or P.auto then a(J.AButton,T('PadSelect','Select'));a(J.LStick,T('PadPointer','Pointer'))
 elseif P.cur and P.cur.kind=='field' then a(J.AButton,T('PadType','Type'))
 elseif P.cur and P.cur.kind=='node' then a(J.AButton,T('PadSelect','Select'))
 else a(J.AButton,T('PadSelect','Select')) end
 a(J.BButton,T('PadBack','Back'))
 if P.kind=='pda' or P.kind=='admin' then a(J.LBumper,P.kind=='admin' and T('PadSections','Sections') or T('PadTabs','Tabs'));a(J.RBumper,'') end
 if P.mode=='tree' then a(J.RStick,T('PadMap','Move map'));a(J.XButton,T('PadZoom','Zoom'));a(J.YButton,'')
 else a(J.RStick,T('PadScroll','Scroll')) end
 if not (P.free or P.auto) then a(J.LStickButton or (Joypad and Joypad.ButtonTextures and Joypad.ButtonTextures[Joypad.LStickButton]),T('PadPointer','Pointer')) end
 a(J.View,T('PadClose','Close'))
 return h
end
function P.Draw(l)
 if not P.engaged or P.osk then return end
 local t=P.cur
 local pulse=.65+.35*math.sin(now()/180)
 if t and not (P.free or P.auto) then
  -- gold: it stands out on the green and on the red (danger) screen colours
  local g={1,.80,.28};local x,y,w,h=t.x-3,t.y-3,t.w+6,t.h+6
  l:drawRect(x,y,w,h,.12*pulse,g[1],g[2],g[3])
  for e=0,2 do l:drawRectBorder(x-e,y-e,w+2*e,h+2*e,(1-.3*e)*pulse,g[1],g[2],g[3]) end
  local c=math.max(6,math.min(14,math.floor(math.min(w,h)/3)))
  for _,q in ipairs({{x-4,y-4,1,1},{x+w+3,y-4,-1,1},{x-4,y+h+3,1,-1},{x+w+3,y+h+3,-1,-1}}) do
   l:drawRect(q[3]>0 and q[1] or q[1]-c+1,q[4]>0 and q[2] or q[2]-1,c,2,1,1,.95,.75)
   l:drawRect(q[3]>0 and q[1] or q[1]-1,q[4]>0 and q[2] or q[2]-c+1,2,c,1,1,.95,.75)
  end
 elseif P.free or P.auto then
  local x,y=math.floor(P.x),math.floor(P.y)
  l:drawRect(x-9,y-1,18,3,.95,0,0,0);l:drawRect(x-1,y-9,3,18,.95,0,0,0)
  l:drawRect(x-8,y,16,1,1,.55,1,.7);l:drawRect(x,y-8,1,16,1,.55,1,.7)
 end
 -- hints
 local root=P.root;if not root then return end
 local tm=getTextManager();local fh=tm:MeasureStringY(UIFont.Small,'Ag');local is=math.max(20,fh+4)
 local h=P.Hints();local w=8
 for _,e in ipairs(h) do w=w+is+4+(e[2]~='' and tm:MeasureStringX(UIFont.Small,e[2])+14 or 2) end
 local sw,sh=screen()
 local rx,ry=ax(root),ay(root);local bottom=ry+(root.height or 0)+(P.kind=='pda' and 34 or 6)
 local x=math.floor(clamp(rx+(root.width or 0)/2-w/2,4,math.max(4,sw-w-4)));local y=math.floor(math.min(sh-is-8,bottom))
 l:drawRect(x,y,w,is+6,.72,0,0,0);l:drawRectBorder(x,y,w,is+6,.6,.3,.75,.45)
 local cx=x+6
 for _,e in ipairs(h) do
  pcall(function() l:drawTextureScaled(e[1],cx,y+3,is,is,1,1,1,1) end);cx=cx+is+4
  if e[2]~='' then l:drawText(e[2],cx,y+3+(is-fh)/2,.88,.96,.9,1,UIFont.Small);cx=cx+tm:MeasureStringX(UIFont.Small,e[2])+14 else cx=cx+2 end
 end
end
----------------------------------------------------------------------------
-- Every frame while engaged (the layer's prerender: after the screen drew its lists).
----------------------------------------------------------------------------
function P.Frame()
 if not P.engaged then return end
 local j=P.Joy();if not j then return end
 P.osk=P.OSK()
 local kind,root,A=P.Surface()
 if kind~=P.kind or root~=P.root then P.kind,P.root=kind,root;P.cur=nil;P.fresh=true end
 if not kind then return end
 local t=now();local dt=clamp((t-(P.at or t))/1000,0,.1);P.at=t
 local list,mode=P.Targets(kind,root);P.list=list
 if mode~=P.mode then P.mode=mode;P.cur=nil end
 if P.osk then return end
 -- the selection of this frame
 local cur=P.Resolve(list,P.cur)
 if not cur and #list>0 then cur=P.First(list) end
 P.cur=cur
 -- a window that draws its own keys (nothing to select): the free pointer, until there is something again
 P.auto=(kind=='window' and #list==0) or (mode=='dock' and (list.own or 0)==0)
 if P.pend and t-P.pend.at<400 and cur then local pd=P.pend;P.pend=nil;local nx=P.Pick(list,cur,pd.dx,pd.dy);if nx then P.cur=nx;cur=nx end end
 local id=j.id
 local sw,sh=screen()
 -- the left stick moves the free pointer
 if P.free or P.auto then
  local mx,my=axis(getJoypadMovementAxisX,id),axis(getJoypadMovementAxisY,id)
  local sp=sh*P.SPEED*dt
  P.x=clamp(P.x+mx*math.abs(mx)*sp,0,sw-1);P.y=clamp(P.y+my*math.abs(my)*sp,0,sh-1)
 elseif cur then P.x,P.y=cur.x+cur.w/2,cur.y+cur.h/2 end
 P.ptr=true
 -- the right stick: the tree's map moves, everything else scrolls
 local rx,ry=axis(getJoypadAimingAxisX,id),axis(getJoypadAimingAxisY,id)
 if mode=='tree' and kind=='pda' then
  if rx~=0 or ry~=0 then
   local sp=sh*P.PAN*dt;root.panX=(root.panX or 0)-rx*math.abs(rx)*sp;root.panY=(root.panY or 0)-ry*math.abs(ry)*sp
  elseif cur and cur.kind=='node' and cur.map and P.moved~=cur.key then
   P.Bring(cur);P.moved=cur.key   -- a node picked with the stick is brought inside the map
  end
 elseif ry~=0 then
  local gapS=P.SCROLL_GAP*(2-math.abs(ry))
  if t-(P.wheelAt or 0)>=gapS*1000 then P.wheelAt=t;P.Wheel(kind,root,ry>0 and 1 or -1) end
 end
end
----------------------------------------------------------------------------
-- Engaging: the layer takes the controller's focus while a mod screen is open.
----------------------------------------------------------------------------
function P.Take(j,p)
 if not P.layer and Layer then P.layer=Layer:new();P.layer:initialise();P.layer:instantiate() end
 local l=P.layer;if not l then return end
 if not P.engaged then
  P.engaged=true;P.at=now();P.cur=nil;P.free=false;P.fresh=true
  P.InstallMouse()
  pcall(function() l:addToUIManager();l:setAlwaysOnTop(true) end)
  local x,y=screen();P.x,P.y=x/2,y/2
 end
 if j.focus==nil or P.grab then
  P.grab=nil
  if j.focus~=nil and j.focus~=l then P.prev=j.focus end   -- given back after (the inventory, ...)
  if setJoypadFocus then pcall(setJoypadFocus,0,l) else j.focus=l end
 end
 if j.focus==l and p and p.setIgnoreInputsForDirection and not P.still then pcall(p.setIgnoreInputsForDirection,p,true);P.still=p end
end
function P.Release()
 local j,p=P.Joy()
 if P.layer then
  local back=P.prev;if not vis(back) then back=nil end
  if j and j.focus==P.layer then if setJoypadFocus then pcall(setJoypadFocus,0,back) else j.focus=back end end
  pcall(function() P.layer:removeFromUIManager() end)
 end
 if P.still then pcall(P.still.setIgnoreInputsForDirection,P.still,false);P.still=nil end
 P.engaged=false;P.ptr=false;P.kind=nil;P.root=nil;P.cur=nil;P.list={};P.free=false;P.pend=nil;P.seen=nil;P.prev=nil
end
function P.Tick()
 local j,p=P.Joy()
 if not j then if P.engaged then P.Release() end;return end
 local kind,root=P.Surface()
 if not kind then if P.engaged then P.Release() end;return end
 if root~=P.seen then P.seen=root;P.grab=true end   -- a screen just opened: it takes the controller even from another one
 if P.OSK() then return end
 P.Take(j,p)
 -- something else holds the focus (a context menu, a dialog): the character may move again until it is back
 if P.still and P.layer and j.focus~=P.layer then pcall(P.still.setIgnoreInputsForDirection,P.still,false);P.still=nil end
end
----------------------------------------------------------------------------
-- The Back-button wheel: 'Survivor PDA', and 'Admin panel' for an admin.
----------------------------------------------------------------------------
function P.OpenPDA()
 local ui=RPGSkillTreeUI and RPGSkillTreeUI.instance
 if ui then P.Close();return end
 local ok,H=pcall(require,'PRPGE_StandaloneHUD')
 if ok and type(H)=='table' and H.Open then H.Open();return end
 local p=getSpecificPlayer and getSpecificPlayer(0)
 if p and RPGSkillTreeUI and RPGSkillTreeUI.open then RPGSkillTreeUI.open(p) end
end
function P.OpenAdmin()
 local ok,A=pcall(require,'PRPGE_AdminConsole')
 if ok and type(A)=='table' and A.Toggle then A.Toggle(getSpecificPlayer and getSpecificPlayer(0)) end
end
function P.InstallWheel()
 if P.wheelOn or not ISBackButtonWheel or type(ISBackButtonWheel.addCommands)~='function' then return P.wheelOn==true end
 P.wheelOn=true
 local add=ISBackButtonWheel.addCommands
 ISBackButtonWheel.addCommands=function(self,...)
  local r=add(self,...)
  if self.playerNum==0 then
   pcall(function()
    self:addSlice('Survivor PDA',getTexture('media/ui/Sidebar/PRPGE/PDA_On_64.png'),P.OpenPDA)
    local okA,A=pcall(require,'PRPGE_AdminConsole')
    if okA and type(A)=='table' and A.Allowed and A.Allowed() then self:addSlice(T('PadAdmin','Admin panel'),getTexture('media/ui/Sidebar/PRPGE/PDA_Off_64.png'),P.OpenAdmin) end
   end)
  end
  return r
 end
 return true
end
if Events then
 local okT,Tick=pcall(require,'PRPGE_Tick')
 if okT and type(Tick)=='table' and Tick.Add then Tick.Add(P.Tick,P.TICK,'Gamepad') end
 if Events.OnGameStart then Events.OnGameStart.Add(P.InstallWheel) end
end
P.InstallWheel()
PRPGE_Pad=P
return P
