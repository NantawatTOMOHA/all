-- 1.10.16 (user 2026-11-05): the SURVIVOR PDA tab on the game's main menu - a small device tab on the right edge
-- that powers on into a PDA screen with WHAT'S NEW (the latest update), FEATURES, HOW TO USE and ABOUT (supported
-- mods, marked when active). Only on the title main menu (never the in-game escape menu, never in a world).
-- Placement (Knox Inventory study): Knox draws the whole background, the left menu column and news cards at the
-- bottom right; Chuckleberry's alert box is bottom right too. The right edge from the top down to ~68 % of the
-- height is free, so the tab and the panel live there. Nothing of the game or of other mods is replaced: own
-- element, own events. Hidden while the main menu's own items are hidden (sub screens), while a Knox news post
-- is open or its camp scene is busy. Seen version / last page in Zomboid/Lua/SurvivorPDA_Menu.txt.
if isServer and isServer() and not (isClient and isClient()) then return {} end
local Words=require 'PRPGE_Words'
local M={VERSION='1.10.16b',FILE='SurvivorPDA_Menu.txt',OPEN_MS=460,CLOSE_MS=240}
local PATH='media/ui/RPGSkillTreeExpanded/'
local TX={}
local function tex(n) local t=TX[n];if t==nil then t=getTexture(PATH..n..'.png') or false;TX[n]=t end;return t or nil end
local P={screen={.010,.030,.021},panel={.014,.046,.032},card={.018,.062,.042},cardHi={.032,.098,.066},edge={.17,.50,.34},
 text={.84,.95,.87},muted={.50,.66,.57},accent={.62,.97,.75},phos={.36,.92,.60},amber={1,.75,.30},gold={1,.83,.40},red={1,.36,.30},
 chassis={.118,.126,.104},chassisL={.180,.190,.160},chassisD={.062,.066,.056},rubber={.036,.039,.035}}
local function now() return getTimestampMs() end
local function T(k,fb) k='UI_PRPGE_'..k;local ok,s=pcall(getText,k);if not ok or s==nil or s==k then return fb or k end;return s end
local function clamp(v,a,b) if v<a then return a elseif v>b then return b end;return v end
local function ease(t) t=clamp(t,0,1);local u=1-t;return 1-u*u*u end
local function wave(ms,period) local p=ms/period;return .5+.5*math.sin((p-math.floor(p))*6.2832) end
-- ONLY the game's own FMOD event sounds here: a mod sound made from a file (clip file = ...) is a FileSound whose
-- tick asks IsoPlayer.getInstance():getX() - on the main menu there is no player, so it threw every frame and never
-- ended (2026-11-05: 5414 errors in 2 minutes, then the window froze)
M.SOUND={open='UIActivateMainMenuItem',close='UIPauseMenuExit',tab='UIActivateTab'}
local function play(k) local s=M.SOUND[k];if s then pcall(function() getSoundManager():playUISound(s) end) end end
local TM=nil
local function tm() if not TM then TM=getTextManager() end;return TM end
local function fh(f) return tm():getFontHeight(f) end
local function tw(f,s) return tm():MeasureStringX(f,s) end

-- the pages
M.TABS={'news','features','help','about'}
-- this update first, then the one before it
M.NEWS={{v=M.VERSION,items={{'Contract','alife'},{'Horde','raidsmp'}}},
 {v='1.10.16',items={{'Device','menu'},{'Pawn','pawn'},{'Parcel','trade'},{'Forge','cloth'}}},
 {v='1.10.15b',items={{'Horde','bandits'},{'Contract','missions'},{'Layout','pad'},{'Kills','monsters'},{'Mail','claim'},{'Gear','guns'}}}}
M.FEATURES={{'Nodes','tree'},{'Danger','danger'},{'Trader','traders'},{'Mail','mail'},{'Bank','bank'},{'CZStar','casino'},
 {'Forge','forge'},{'Contract','alife'},{'Server','admin'},{'Layout','settings'}}
-- supported mods (COMPATIBILITY.md): a name and the mod ids that count as active
M.MODS={{'Project A-Life',{'ProjectALifeNPCs'}},{'Knox Inventory',{'KnoxInventory','KnoxInventoryBeta'}},{'Viewpoint',{'Viewpoint'}},
 {'Bandits',{'Bandits','Bandits2'}},{'Companion Dogs',{'CompanionDogs'}},{'Stay With Me',{'Bridge'}},{'Inventory Tetris',{'INVENTORY_TETRIS'}},
 {'Minimal Sidebar',{'MinimalSidebar'}},{'Minidoracat UI',{'MinidoracatUIFor42'}},{'Guns of Marz',{'GunsOfMarz','MarzGuns'}},
 {'Guns of Tien',{'GoMExtensionGunsOfTien','GoMExtensionGunsOfTienPost93'}},{'Complete Vanilla Firearms',{'ExtendedVanillaWeapons'}},
 {'Brita Weapon Pack',{'BritaCompleteB4221Fixed'}},{'Escape From Zomboid',{'EscapeFromZomboidFirearms'}},{'Xanny Arms',{'XannyArmsCore'}},
 {'GaelGunStore',{'GaelGunStore_B42'}},{'Martial Arts - V3',{'SenatorMartialArtsCore'}},{"Senator's Martial Arms",{'SenatorMartialArms'}},
 {'Silent Hill Monsters',{'SilentHillMonsters'}},{'Cry of Fear Monsters',{'CryOfFearMonsters'}},{'Special Infected',{'CheolsSpecialInfected_All'}},
 {'Dying Light X Zomboid',{'DyingLightZombies'}},{'Knox Aberrations',{'KnoxAberrations'}},{'The Mutants',{'PZTheMutants'}},{'More Traits',{'MoreTraits'}}}

-- saved state
M.state={seen='',tab='news'}
function M.Load()
 local ok,r=pcall(getFileReader,M.FILE,false);if not ok or not r then return end
 local line=r:readLine()
 while line do local k,v=string.match(line,'^(%a+)=(.*)$');if k then M.state[k]=v end;line=r:readLine() end
 r:close()
end
function M.Save()
 local ok,w=pcall(getFileWriter,M.FILE,true,false);if not ok or not w then return end
 w:write('seen='..tostring(M.state.seen or '')..'\n');w:write('tab='..tostring(M.state.tab or 'news')..'\n');w:close()
end
local active=nil
local function isActive(ids)
 if not active then active={};local ok,l=pcall(getActivatedMods)
  if ok and l then local okN,n=pcall(function() return l:size() end)
   for i=0,(okN and n or 0)-1 do local okI,id=pcall(function() return l:get(i) end)
    if okI and id then id=tostring(id);active[id]=true;active[(string.gsub(id,'^\\',''))]=true end end end end
 for _,id in ipairs(ids) do if active[id] then return true end end;return false
end

-- word wrap (PRPGE_Words: CJK text breaks between characters), cached
local WRAP={};local wrapN=0
local function wrap(s,f,w)
 local key=tostring(f)..'|'..math.floor(w)..'|'..s;local c=WRAP[key];if c then return c end
 local ws,js=Words.Split(s);local out={};local a=1
 local i=1
 while i<=#ws do
  local b=i
  while b+1<=#ws and tw(f,Words.Concat(ws,js,a,b+1))<=w do b=b+1 end
  out[#out+1]=Words.Concat(ws,js,a,b);a=b+1;i=a
 end
 if #out==0 then out[1]='' end
 wrapN=wrapN+1;if wrapN>400 then WRAP,wrapN={},0 end
 WRAP[key]=out;return out
end

local UI=ISUIElement:derive('PRPGE_MenuInfo')
M.UI=UI
function UI:new()
 local o=ISUIElement.new(self,0,0,10,10);o.keepOnScreen=false;o.anchorLeft=false;o.anchorRight=true
 o.open=false;o.k=0;o.from=0;o.to=0;o.at=0;o.tab=M.state.tab or 'news';o.tabAt=now();o.scroll={};o.hits={};o.hover=nil;o.born=now()
 return o
end
function UI:Scale() local sh=getCore():getScreenHeight();return clamp(sh/1080,.8,2.2) end
-- collapsed tab and open panel rectangles in screen coordinates
function UI:Rects()
 local sw,sh=getCore():getScreenWidth(),getCore():getScreenHeight();local s=self:Scale()
 local hw,hh=math.floor(236*s),math.floor(52*s)
 local tab={x=sw-hw,y=math.floor(sh*.15),w=hw,h=hh}
 local pw=math.floor(clamp(sw*.34,440*s,780*s));pw=math.min(pw,sw-math.floor(40*s))
 local top=math.floor(sh*.07);local ph=math.floor(math.min(sh*.68-top,760*s))
 local panel={x=sw-pw-math.floor(22*s),y=top,w=pw,h=ph}
 return tab,panel,s
end
function UI:Place()
 local tab,panel=self:Rects()
 local r=(self.open or self.k>0) and panel or tab
 self:setWidth(r.w);self:setHeight(r.h);self:setX(r.x);self:setY(r.y)
end
function UI:Toggle()
 local t=now();local k=self:Level(t)
 self.from=k;self.open=not self.open;self.to=self.open and 1 or 0;self.at=t
 if self.open then M.state.seen=M.VERSION;M.Save();play('open');self.tabAt=t+M.OPEN_MS*.6 else play('close') end
 self:Place()
end
function UI:Level(t)
 local d=self.open and M.OPEN_MS or M.CLOSE_MS
 local f=clamp((t-self.at)/d,0,1);return self.from+(self.to-self.from)*f
end
function UI:SetTab(id) if id~=self.tab then self.tab=id;self.tabAt=now();M.state.tab=id;M.Save();play('tab') end end
function UI:hit(x,y,w,h,fn,id) self.hits[#self.hits+1]={x=x,y=y,w=w,h=h,fn=fn,id=id} end
function UI:mouse() return getMouseX()-self:getAbsoluteX(),getMouseY()-self:getAbsoluteY() end
function UI:over(x,y,w,h) local mx,my=self:mouse();return mx>=x and my>=y and mx<x+w and my<y+h end
function UI:onMouseDown(x,y)
 for i=#self.hits,1,-1 do local h=self.hits[i];if x>=h.x and y>=h.y and x<h.x+h.w and y<h.y+h.h then h.fn(self);return true end end
 return true
end
function UI:onMouseWheel(d)
 if not self.open then return false end
 local s=self:Scale();local c=self.scroll[self.tab] or 0;self.scroll[self.tab]=c-d*math.floor(64*s);return true
end

-- drawing helpers
function UI:box(x,y,w,h,c,a) self:drawRect(x,y,w,h,a or 1,c[1],c[2],c[3]) end
function UI:border(x,y,w,h,c,a) self:drawRectBorder(x,y,w,h,a or 1,c[1],c[2],c[3]) end
function UI:txt(s,x,y,c,a,f) self:drawText(s,x,y,c[1],c[2],c[3],a or 1,f or UIFont.Small) end
function UI:txtR(s,x,y,c,a,f) self:drawTextRight(s,x,y,c[1],c[2],c[3],a or 1,f or UIFont.Small) end
function UI:img(n,x,y,w,h,a,c) local t=tex(n);if t then c=c or {1,1,1};self:drawTextureScaled(t,x,y,w,h,a or 1,c[1],c[2],c[3]) end end
function UI:tile(n,x,y,w,h,ox,oy,a,c)
 local t=tex(n);if not t then return end;c=c or {1,1,1}
 ox=ox-math.floor(ox/256)*256;oy=oy-math.floor(oy/256)*256
 for ty=y-oy,y+h,256 do for tx=x-ox,x+w,256 do self:drawTextureScaled(t,tx,ty,256,256,a,c[1],c[2],c[3]) end end
end
function UI:icon(n,x,y,sz,a,c) self:img('PRPGE_UI_Info'..n,x,y,sz,sz,a,c) end
function UI:glow(x,y,w,h,a,c) self:img('PRPGE_PDA_Glow',x,y,w,h,a,c or P.phos) end

-- the collapsed tab
function UI:RenderTab(t,s)
 local w,h=self.width,self.height;local hov=self:over(0,0,w,h)
 local fresh=M.state.seen~=M.VERSION
 local pulse=wave(t,1800)
 local slide=hov and 0 or math.floor(8*s)
 local x=slide
 self:glow(x-30*s,-h*.6,w+40*s,h*2.2,(hov and .28 or .16)+.06*pulse)
 self:box(x,0,w-x,h,P.chassisD,.96);self:box(x+2,2,w-x-2,h-4,P.chassis,.98)
 self:box(x+2,2,w-x-2,1,P.chassisL,.9)
 -- the screen strip
 local sx,sy,sw2,sh2=x+math.floor(8*s),math.floor(7*s),w-x-math.floor(14*s),h-math.floor(14*s)
 self:box(sx,sy,sw2,sh2,P.screen,1)
 self:setStencilRect(sx,sy,sw2,sh2)
 self:tile('PRPGE_PDA_Scan',sx,sy,sw2,sh2,0,0,.7)
 local band=(t/9)-math.floor((t/9)/(sh2+60))*(sh2+60)-30
 self:img('PRPGE_PDA_Band',sx,sy+band,sw2,math.floor(24*s),.35,P.phos)
 self:clearStencilRect()
 self:border(sx,sy,sw2,sh2,P.edge,hov and .95 or .6)
 local isz=math.floor(sh2-6*s)
 self:glow(sx,sy-isz*.3,isz*1.6,isz*1.6,.25+.15*pulse)
 self:icon('Device',sx+math.floor(4*s),sy+math.floor(3*s),isz,1,P.accent)
 local tx=sx+isz+math.floor(10*s)
 self:txt(T('PMN_tab','SURVIVOR PDA'),tx,sy+math.floor(2*s),hov and P.accent or P.text,1,UIFont.Medium)
 local sub=(fresh and T('PMN_tab_new','NEW UPDATE') or T('PMN_tab_info','INFO'))..'  '..M.VERSION
 self:txt(sub,tx,sy+math.floor(2*s)+fh(UIFont.Medium),fresh and P.gold or P.muted,fresh and (.65+.35*pulse) or .9)
 -- the power LED
 local lx,ly=x+math.floor(3*s),math.floor(h/2-3*s)
 self:box(lx,ly,math.floor(3*s),math.floor(6*s),fresh and P.gold or P.phos,.5+.5*pulse)
 self.hits={};self:hit(0,0,w,h,function(ui) ui:Toggle() end)
end

-- one page of content; returns its full height
function UI:RenderPage(x,y,w,t,s)
 local tab=self.tab;local age=t-self.tabAt
 local function inA(i) return ease((age-i*45)/260) end
 local pad=math.floor(10*s);local yy=y
 local SM,MD,LG=UIFont.Small,UIFont.Medium,UIFont.Large
 local function card(i,ic,title,body,hy)
  local a=inA(i);if a<=0 then return 0 end
  local off=math.floor((1-a)*24*s);local isz=math.floor(40*s)
  local lines=wrap(body,SM,w-isz-pad*4)
  local ch=math.max(isz+pad*2,fh(MD)+#lines*fh(SM)+pad*2+4)
  local cx=x+off;local hov=self:over(cx,hy,w,ch)
  self:box(cx,hy,w,ch,hov and P.cardHi or P.card,.92*a);self:border(cx,hy,w,ch,P.edge,(hov and .9 or .45)*a)
  self:box(cx,hy,math.floor(3*s),ch,P.phos,(hov and 1 or .6)*a)
  self:glow(cx+pad-isz*.4,hy+pad-isz*.4,isz*1.8,isz*1.8,(.12+(hov and .18 or 0))*a)
  self:icon(ic,cx+pad,hy+pad,isz,a,P.accent)
  local tx=cx+isz+pad*2
  self:txt(title,tx,hy+pad-2,hov and P.accent or P.text,a,MD)
  for k,l in ipairs(lines) do self:txt(l,tx,hy+pad+fh(MD)+(k-1)*fh(SM),P.muted,a,SM) end
  return ch
 end
 if tab=='news' then
  local a=inA(0)
  self:glow(x-20*s,yy-30*s,w*.7,fh(LG)*3,.18*a)
  self:txt(T('PMN_news_head','WHAT\'S NEW'),x,yy,P.muted,a,SM);yy=yy+fh(SM)
  self:txt(T('PMN_version','VERSION')..' '..M.VERSION,x,yy,P.accent,a,LG);yy=yy+fh(LG)+2
  for _,l in ipairs(wrap(T('PMN_news_sub','The latest update of the Survivor PDA.'),SM,w)) do self:txt(l,x,yy,P.text,a*.9,SM);yy=yy+fh(SM) end
  yy=yy+pad
  local i=0
  for g,grp in ipairs(M.NEWS) do
   if g>1 then i=i+1;local ag=inA(i);yy=yy+pad
    self:box(x,yy+math.floor(fh(SM)/2),w,1,P.edge,ag*.6)
    local lab=' '..T('PMN_news_earlier','EARLIER')..' '..grp.v..' ';local lw=tw(SM,lab)
    self:box(x+pad,yy,lw,fh(SM),P.screen,ag);self:txt(lab,x+pad,yy,P.muted,ag,SM);yy=yy+fh(SM)+pad end
   for _,n in ipairs(grp.items) do i=i+1
    local h=card(i,n[1],T('PMN_n_'..n[2]..'_t',n[2]),T('PMN_n_'..n[2]..'_d',''),yy);yy=yy+h+pad end
  end
 elseif tab=='features' then
  self:txt(T('PMN_feat_head','EVERYTHING ON YOUR PDA'),x,yy,P.muted,inA(0),SM);yy=yy+fh(SM)+pad
  for i,n in ipairs(M.FEATURES) do
   local h=card(i,n[1],T('PMN_f_'..n[2]..'_t',n[2]),T('PMN_f_'..n[2]..'_d',''),yy);yy=yy+h+pad
  end
 elseif tab=='help' then
  self:txt(T('PMN_help_head','HOW TO USE IT'),x,yy,P.muted,inA(0),SM);yy=yy+fh(SM)+pad
  local key='K';pcall(function() local c=getCore():getKey('RPGSkillTree_ToggleSkillTree');if c and c>0 then key=Keyboard.getKeyName(c) or key end end)
  local adm='F7';pcall(function() local c=getCore():getKey('PRPGE_AdminPanel');if c and c>0 then adm=Keyboard.getKeyName(c) or adm end end)
  local rows={{key,'open'},{'PDA','sidebar'},{'PAD','pad'},{'TAB','tabs'},{'SHIFT+'..adm,'admin'},{'Aa','lang'}}
  for i,r in ipairs(rows) do
   local a=inA(i);if a>0 then
    local cap=r[1];local kw=math.max(math.floor(46*s),tw(SM,cap)+pad*2);local kh=fh(SM)+math.floor(10*s)
    local body=T('PMN_h_'..r[2],'');local lines=wrap(body,SM,w-kw-pad*3)
    local rh=math.max(kh,#lines*fh(SM))+pad
    local off=math.floor((1-a)*24*s)
    self:box(x+off,yy,kw,kh,P.chassisL,a);self:box(x+off+2,yy+2,kw-4,kh-5,P.chassis,a);self:box(x+off,yy+kh-3,kw,3,P.chassisD,a)
    self:drawTextCentre(cap,x+off+kw/2,yy+math.floor(4*s),P.text[1],P.text[2],P.text[3],a,SM)
    for k,l in ipairs(lines) do self:txt(l,x+off+kw+pad*2,yy+(k-1)*fh(SM)+math.floor(3*s),P.text,a*.92,SM) end
    yy=yy+rh+pad*.5
   end
  end
 else
  local a=inA(0)
  self:icon('Device',x,yy,math.floor(56*s),a,P.accent)
  local tx=x+math.floor(68*s)
  self:txt(T('PMN_tab','SURVIVOR PDA'),tx,yy,P.accent,a,LG)
  self:txt(T('PMN_about_by','Made by Batoonchi for Build 42.21'),tx,yy+fh(LG),P.text,a,SM)
  self:txt(T('PMN_version','VERSION')..' '..M.VERSION..'   '..T('PMN_about_langs','13 languages'),tx,yy+fh(LG)+fh(SM),P.muted,a,SM)
  yy=yy+math.max(math.floor(60*s),fh(LG)+fh(SM)*2)+pad
  for _,l in ipairs(wrap(T('PMN_about_text',''),SM,w)) do self:txt(l,x,yy,P.text,a*.9,SM);yy=yy+fh(SM) end
  yy=yy+pad
  self:txt(T('PMN_about_mods','SUPPORTED MODS'),x,yy,P.muted,a,SM)
  self:txtR(T('PMN_about_on','green = active in your mod list'),x+w,yy,P.muted,a*.8,SM);yy=yy+fh(SM)+pad*.5
  local cols=2;local cw=math.floor((w-pad)/cols);local rh=fh(SM)+math.floor(10*s)
  for i,m in ipairs(M.MODS) do
   local ai=inA(1+math.floor((i-1)/cols));if ai>0 then
    local c=(i-1)-math.floor((i-1)/cols)*cols;local cx=x+c*(cw+pad);local cy=yy+math.floor((i-1)/cols)*(rh+4)
    local on=isActive(m[2])
    self:box(cx,cy,cw,rh,on and P.cardHi or P.card,.9*ai);self:border(cx,cy,cw,rh,on and P.phos or P.edge,(on and .8 or .35)*ai)
    local d=math.floor(6*s);self:box(cx+pad,cy+math.floor(rh/2-d/2),d,d,on and P.phos or P.chassisL,ai)
    self:txt(m[1],cx+pad*2+d,cy+math.floor(5*s),on and P.text or P.muted,ai,SM)
   end
  end
  yy=yy+math.ceil(#M.MODS/cols)*(rh+4)
 end
 return yy-y
end

-- the open panel: a PDA casing with a screen that powers on like a CRT
function UI:RenderPanel(t,s,k)
 local W,H=self.width,self.height;local SM,MD=UIFont.Small,UIFont.Medium
 local opening=self.open
 -- k 0..1: casing slides in (0..0.45), the screen line (0.35..0.55), then the screen opens (0.5..1)
 local slide=ease(k/.45);local ox=math.floor((1-slide)*(W*.6))
 self:glow(ox-W*.15,-H*.1,W*1.3,H*1.2,.12*slide)
 local m=math.floor(10*s)
 self:box(ox,0,W,H,P.chassisD,.97*slide);self:box(ox+2,2,W-4,H-4,P.chassis,.98*slide)
 self:box(ox+2,2,W-4,2,P.chassisL,.9*slide);self:box(ox+2,H-4,W-4,2,P.rubber,.9*slide)
 for _,c in ipairs({{m,m},{W-m-6*s,m},{m,H-m-6*s},{W-m-6*s,H-m-6*s}}) do
  self:box(ox+c[1],c[2],math.floor(6*s),math.floor(6*s),P.chassisD,slide);self:box(ox+c[1]+2,c[2]+2,math.floor(6*s)-4,math.floor(6*s)-4,P.chassisL,slide*.8) end
 -- casing label + LED + speaker grille
 local lx=ox+math.floor(26*s)
 self:txt(T('PMN_casing','SURVIVOR PDA MK-II'),lx,math.floor(8*s),P.muted,slide*.75,SM)
 local led=wave(t,1400);self:box(ox+W-math.floor(40*s),math.floor(13*s),math.floor(8*s),math.floor(5*s),P.phos,(.35+.65*led)*slide)
 for i=0,5 do self:box(ox+W/2-math.floor(36*s)+i*math.floor(13*s),H-math.floor(14*s),math.floor(8*s),math.floor(3*s),P.rubber,slide) end
 -- the screen
 local sx,sy=ox+math.floor(18*s),math.floor(30*s);local sw2,sh2=W-math.floor(36*s),H-math.floor(54*s)
 self:box(sx-2,sy-2,sw2+4,sh2+4,P.rubber,slide)
 local on=clamp((k-.5)/.5,0,1);local line=clamp((k-.35)/.2,0,1)
 local vis=math.floor(sh2*ease(on));local vy=sy+math.floor((sh2-vis)/2)
 self:box(sx,sy,sw2,sh2,P.screen,slide)
 if line>0 and on<1 then local lw=math.floor(sw2*ease(line));self:box(sx+(sw2-lw)/2,sy+sh2/2-1,lw,2,P.accent,(1-on)*.9);self:glow(sx+(sw2-lw)/2,sy+sh2/2-20*s,lw,40*s,.35*(1-on)) end
 if vis>2 then
  self:setStencilRect(sx,vy,sw2,vis)
  local frame=math.floor(t/83)
  self:glow(sx+sw2*.1,sy-sh2*.2,sw2*.8,sh2*1.4,.08)
  local noiseA=.10+.35*(1-on);local nn=frame-math.floor(frame/3)*3+1
  self:tile('PRPGE_PDA_Noise'..nn,sx,vy,sw2,vis,frame*97,frame*57,noiseA,P.phos)
  -- header
  local pad=math.floor(12*s);local hx,hy=sx+pad,sy+pad
  local a=ease((k-.75)/.25)
  self:icon('Device',hx,hy,math.floor(26*s),a,P.accent)
  self:txt(T('PMN_tab','SURVIVOR PDA'),hx+math.floor(34*s),hy,P.accent,a,MD)
  local blink=(math.floor(t/530)-math.floor(math.floor(t/530)/2)*2)==0
  self:txt(T('PMN_link','SURVIVOR.NET LINK')..(blink and ' _' or ''),hx+math.floor(34*s),hy+fh(MD)+1,P.muted,a,SM)
  -- signal bars + close key
  local cxk=sx+sw2-pad-math.floor(26*s);local cyk=hy
  local hovX=self:over(cxk,cyk,math.floor(26*s),math.floor(26*s))
  self:border(cxk,cyk,math.floor(26*s),math.floor(26*s),hovX and P.red or P.edge,a)
  self:drawTextCentre('X',cxk+13*s,cyk+math.floor(13*s-fh(SM)/2),(hovX and P.red or P.text)[1],(hovX and P.red or P.text)[2],(hovX and P.red or P.text)[3],a,SM)
  for i=1,4 do local lvl=wave(t+i*140,1600);local bh=math.floor((4+i*4)*s)
   self:box(cxk-math.floor(16*s)-(5-i)*math.floor(7*s),cyk+math.floor(22*s)-bh,math.floor(5*s),bh,P.phos,a*(.45+.55*lvl)) end
  self:txtR(T('PMN_fw','FIRMWARE')..' '..M.VERSION,cxk-math.floor(52*s),cyk+math.floor(2*s),P.muted,a,SM)
  -- tabs
  local ty=hy+math.floor(42*s);local tabsW=sw2-pad*2;local n=#M.TABS;local tbw=math.floor(tabsW/n);local tbh=fh(SM)+math.floor(12*s)
  self.hits={}
  for i,id in ipairs(M.TABS) do
   local bx=hx+(i-1)*tbw;local sel=self.tab==id;local hov=self:over(bx,ty,tbw-4,tbh)
   self:box(bx,ty,tbw-4,tbh,sel and P.cardHi or P.card,a*(sel and 1 or .8));self:border(bx,ty,tbw-4,tbh,sel and P.phos or P.edge,a*(sel and .9 or (hov and .8 or .4)))
   if sel then self:box(bx,ty+tbh-2,tbw-4,2,P.accent,a);self:glow(bx,ty-tbh*.3,tbw-4,tbh*1.6,.14*a) end
   local label=T('PMN_t_'..id,id)
   local f=SM;if tw(f,label)>tbw-12 then label=string.sub(label,1,math.max(3,math.floor(#label*(tbw-12)/tw(f,label))-1)) end
   self:drawTextCentre(label,bx+(tbw-4)/2,ty+math.floor(6*s),(sel and P.accent or (hov and P.text or P.muted))[1],(sel and P.accent or (hov and P.text or P.muted))[2],(sel and P.accent or (hov and P.text or P.muted))[3],a,SM)
   if a>.5 then self:hit(bx,ty,tbw-4,tbh,function(ui) ui:SetTab(id) end) end
  end
  -- page with scrolling
  local cy=ty+tbh+pad;local ch=sy+sh2-cy-fh(SM)-pad*2;local cw=sw2-pad*2-math.floor(10*s)
  local sc=self.scroll[self.tab] or 0
  -- one clip at a time (the game nests stencils): screen clip off, page clip on, then the screen clip again
  self:clearStencilRect()
  local py0=math.max(cy,vy);local ph0=math.max(0,math.min(cy+ch,vy+vis)-py0)
  local full=0
  if ph0>0 then self:setStencilRect(hx,py0,cw+math.floor(10*s),ph0)
   if a>0 then full=self:RenderPage(hx,cy+sc,cw,t,s) end
   self:clearStencilRect() end
  self:setStencilRect(sx,vy,sw2,vis)
  local maxS=math.min(0,ch-full-pad);if sc<maxS then sc=maxS end;if sc>0 then sc=0 end;self.scroll[self.tab]=sc
  if full>ch then local bh=math.max(math.floor(20*s),math.floor(ch*ch/full));local by=cy+math.floor((-sc)/(full-ch)*(ch-bh))
   self:box(hx+cw+math.floor(4*s),cy,math.floor(3*s),ch,P.card,a);self:box(hx+cw+math.floor(4*s),by,math.floor(3*s),bh,P.phos,a*.8) end
  -- footer ticker
  local fy=sy+sh2-fh(SM)-pad
  self:box(sx+pad,fy-math.floor(5*s),sw2-pad*2,1,P.edge,a*.5)
  local foot=T('PMN_footer','> IN GAME: PRESS [KEY] TO OPEN THE PDA')
  local key='K';pcall(function() local c=getCore():getKey('RPGSkillTree_ToggleSkillTree');if c and c>0 then key=Keyboard.getKeyName(c) or key end end)
  foot=string.gsub(foot,'%[KEY%]',key)
  self:txt(foot..(blink and ' _' or ''),sx+pad,fy,P.phos,a*.85,SM)
  -- glass: scanlines, a rolling band and the vignette
  self:tile('PRPGE_PDA_Scan',sx,vy,sw2,vis,0,0,.75)
  local band=(t/7)-math.floor((t/7)/(sh2+120))*(sh2+120)-60
  self:img('PRPGE_PDA_Band',sx,sy+band,sw2,math.floor(60*s),.10,P.phos)
  self:img('PRPGE_PDA_Vignette',sx,sy,sw2,sh2,.55)
  self:clearStencilRect()
  if a>.5 then self:hit(cxk,cyk,math.floor(26*s),math.floor(26*s),function(ui) ui:Toggle() end) end
 end
 self:border(sx,sy,sw2,sh2,P.edge,.5*slide)
end

function UI:prerender() end
function UI:render()
 local t=now();local s=self:Scale();local k=self:Level(t)
 if not self.open and k<=0 then
  if self.width~=self:Rects().w then self:Place() end
  self:RenderTab(t,s)
 else
  if self.open and isKeyDown and Keyboard and isKeyDown(Keyboard.KEY_ESCAPE) then self:Toggle() return end
  self:RenderPanel(t,s,k)
  if not self.open and k<=0 then self:Place() end
 end
end

-- life cycle
function M.Main() local m=MainScreen and MainScreen.instance;return m end
function M.ShouldShow()
 local m=M.Main();if not m or m.inGame then return false end
 local okV,vis=pcall(function() return m:getIsVisible() end);if not okV or not vis then return false end
 if m.bottomPanel then local okB,b=pcall(function() return m.bottomPanel:getIsVisible() end);if okB and not b then return false end end
 if KnoxMenuNewsReader and KnoxMenuNewsReader.instance then return false end
 if KnoxMenuScene then
  if KnoxMenuScene.uiHidden then return false end
  local sc=KnoxMenuScene.instance;if sc and sc.mode and sc.mode~='idle' then return false end
 end
 return true
end
function M.Create()
 if M.ui then return end
 M.Load()
 local o=UI:new();o:initialise();o:instantiate();o:setAlwaysOnTop(true);o:addToUIManager();o:Place()
 M.ui=o;M.next=0
end
function M.Destroy() if M.ui then pcall(function() M.ui:removeFromUIManager() end);M.ui=nil end end
function M.Poll()
 local t=now();if M.next and t<M.next then return end;M.next=t+200
 local show=M.ShouldShow()
 if show and not M.ui then M.Create() end
 if M.ui then
  local vis=M.ui:getIsVisible()
  if show~=vis then M.ui:setVisible(show);if not show and M.ui.open then M.ui.open=false;M.ui.from=0;M.ui.to=0;M.ui.at=0;M.ui:Place() end end
 end
end
function M.OnResolution() if M.ui then M.ui:Place() end;WRAP,wrapN={},0 end
if Events then
 if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(function() M.Create() end) end
 if Events.OnPreUIDraw then Events.OnPreUIDraw.Add(function() if M.ui or not M.gone then M.Poll() end end) end
 if Events.OnResolutionChange then Events.OnResolutionChange.Add(M.OnResolution) end
 if Events.OnGameStart then Events.OnGameStart.Add(function() M.gone=true;M.Destroy() end) end
end
PRPGE_MenuInfo=M
return M
