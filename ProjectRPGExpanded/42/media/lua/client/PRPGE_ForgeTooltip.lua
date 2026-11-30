-- Survivor PDA 1.0.12: the item tooltip of a forged (or RPG-enhanced) weapon says so (user: "clear that it is improved
-- in the details of that weapon"): a panel joined under the game's own tooltip with the level (FORGED +3, the RPG
-- +level beside it) and what it adds - damage, durability, reach, extra hits - in the forge level's colour, then
-- its extra random bonuses in their own part (BONUSES n / 3). Drawn after
-- the vanilla ISToolTipInv:render, only when it drew (no context menu open); the lines are built once per weapon and
-- level, not every frame.
if PRPGE_ForgeTooltip then return PRPGE_ForgeTooltip end
local FD=require 'PRPGE_ForgeData'
local P={cache={}}
local function T(k,fb)
 local ok,TC=pcall(require,'PRPGE_TradersClient')
 if ok and type(TC)=='table' and TC.T then local ok2,s=pcall(TC.T,k,fb);if ok2 and type(s)=='string' then return s end end
 return fb
end
local function pct(x) local v=math.floor((x-1)*1000+.5)/10;if v==math.floor(v) then return '+'..math.floor(v)..'%' end;return '+'..v..'%' end
-- the lines of a weapon (nil = nothing to add)
function P.Lines(item)
 local okH,has=pcall(function() return item:hasModData() end);if okH and has==false then return nil end   -- (getModData would create it on every weapon hovered)
 local ok,md=pcall(function() return item:getModData() end);if not ok or type(md)~='table' then return nil end
 local f=FD.Level(item);local r=math.max(0,math.floor(tonumber(md.RPGEnhanceLevel) or 0))
 if f<=0 and r<=0 then return nil end
 local pk='';for _,a in ipairs(FD.ActivePerks and FD.ActivePerks(item,f) or {}) do pk=pk..a.key..a.step end
 local key=(item.getID and item:getID() or 0)..':'..f..':'..r..':'..pk..':'..(P.lang or '')
 local c=P.cache[key];if c then return c end
 local b=FD.Bonus(r,f);local col=FD.Color(f)
 local head
 if f>0 then head=T('FG_tip_forged','FORGED')..' '..FD.Tag(f);
 else head=T('FG_tip_enh','ENHANCED')..' +'..r end
 local out={head=head,col=col,rows={}}
 if b.dmg>1 then out.rows[#out.rows+1]={T('FG_dmg','Damage'),pct(b.dmg)} end
 if b.dura>1 then out.rows[#out.rows+1]={T('FG_dura','Durability'),pct(b.dura)} end
 if b.range>1 then out.rows[#out.rows+1]={T('FG_tip_range','Reach'),pct(b.range)} end
 if b.maxHit>0 then out.rows[#out.rows+1]={T('FG_tip_hit','Extra hits'),'+'..b.maxHit} end
 -- user: the extra random bonuses in their own part, under the main ones (up to 3: +5, +7, +10)
 out.perks={}
 for _,a in ipairs(FD.ActivePerks and FD.ActivePerks(item,f) or {}) do out.perks[#out.perks+1]={FD.Tag(a.at)..'  '..T('FG_perk_'..a.key,a.key),FD.PerkText(a.key,a.step),FD.Color(a.at)} end
 if #out.perks>0 then out.phead=T('FG_perks','BONUSES')..'  '..#out.perks..' / '..#FD.PERK_AT end
 local tm=getTextManager and getTextManager()
 local function w(s) if tm then local okW,v=pcall(function() return tm:MeasureStringX(UIFont.Small,s) end);if okW and v then return v end end;return #s*7 end
 local lw,vw=w(out.head),0
 for _,row in ipairs(out.rows) do lw=math.max(lw,w(row[1]));vw=math.max(vw,w(row[2])) end
 for _,row in ipairs(out.perks) do lw=math.max(lw,w(row[1]));vw=math.max(vw,w(row[2])) end
 out.lw=lw;out.vw=vw;out.nw=out.phead and w(out.phead) or 0
 local okH,fh=pcall(function() return tm:getFontHeight(UIFont.Small) end);out.lh=okH and tonumber(fh) or 16
 local n=0;for _ in pairs(P.cache) do n=n+1 end;if n>64 then P.cache={} end
 P.cache[key]=out;return out
end
-- 1.0.12 (user): a woven piece of clothing (MARROW WEAVING) says so too: WOVEN +N, what its levels add (protection,
-- warmth, resistances, durability) and its bonuses
local function CF() local ok,C=pcall(require,'PRPGE_ClothForgeData');return ok and type(C)=='table' and C or nil end
function P.ClothLines(item)
 local C=CF();if not C then return nil end
 local okH,has=pcall(function() return item:hasModData() end);if okH and has==false then return nil end
 local ok,md=pcall(function() return item:getModData() end);if not ok or type(md)~='table' or not md.PRPGE_CBase then return nil end
 local f=C.Level(item);local act=C.ActivePerks(item,f);if f<=0 and #act==0 then return nil end
 local pk='';for _,a in ipairs(act) do pk=pk..a.key..a.step end
 local key='c'..(item.getID and item:getID() or 0)..':'..f..':'..pk..':'..(P.lang or '')
 local c=P.cache[key];if c then return c end
 local out={head=T('CF_tip_woven','WOVEN')..' '..C.Tag(f),col=C.Color(f),rows={},perks={}}
 local NAMES={BiteDefense={'CF_bite','Bite protection',1},ScratchDefense={'CF_scratch','Scratch protection',1},BulletDefense={'CF_bullet','Bullet protection',1},
  Insulation={'CF_ins','Warmth',100},Windresistance={'CF_wind','Wind protection',100},WaterResistance={'CF_water','Rain protection',100}}
 for _,st in ipairs(C.MAIN) do local b=tonumber(md['PRPGE_CB_'..st]);local v=b and C.StatAt(md,st,f)
  if b and v and v>b+1e-6 then local e=NAMES[st];out.rows[#out.rows+1]={T(e[1],e[2]),'+'..math.floor((v-b)*e[3]+.5)} end end
 local cb=tonumber(md.PRPGE_CB_ConditionMax);local cm=cb and C.CondMaxAt(md,f)
 if cb and cm and cm>cb then out.rows[#out.rows+1]={T('FG_dura','Durability'),pct(cm/cb)} end
 for _,a in ipairs(act) do out.perks[#out.perks+1]={C.Tag(a.at)..'  '..T('CF_perk_'..a.key,a.key),C.PerkText(a.key,a.step),C.Color(a.at)} end
 if #out.perks>0 then out.phead=T('FG_perks','BONUSES')..'  '..#out.perks..' / '..#C.PERK_AT end
 local tm=getTextManager and getTextManager()
 local function w(s) if tm then local okW,v=pcall(function() return tm:MeasureStringX(UIFont.Small,s) end);if okW and v then return v end end;return #s*7 end
 local lw,vw=w(out.head),0
 for _,row in ipairs(out.rows) do lw=math.max(lw,w(row[1]));vw=math.max(vw,w(row[2])) end
 for _,row in ipairs(out.perks) do lw=math.max(lw,w(row[1]));vw=math.max(vw,w(row[2])) end
 out.lw=lw;out.vw=vw;out.nw=out.phead and w(out.phead) or 0
 local okF,fh=pcall(function() return tm:getFontHeight(UIFont.Small) end);out.lh=okF and tonumber(fh) or 16
 local n=0;for _ in pairs(P.cache) do n=n+1 end;if n>64 then P.cache={} end
 P.cache[key]=out;return out
end
function P.Draw(self)
 local item=self.item;if not item then return end
 local C=CF();local cloth=C and C.IsCloth(item)
 if not cloth and not FD.IsWeapon(item) then return end
 local L=cloth and P.ClothLines(item) or (not cloth and P.Lines(item)) or nil;if not L then return end
 local pad,lh=8,L.lh
 local h=pad*2+lh*(#L.rows+1)+4
 if #L.perks>0 then h=h+10+lh*(#L.perks+1) end
 local w=math.max(self.width,L.lw+L.vw+pad*3+10,L.nw+pad*2)
 local y=self.height
 local sh=getCore and getCore():getScreenHeight() or 1080
 if self:getAbsoluteY()+self.height+h>sh then y=-h end
 local bg,bc=self.backgroundColor or {r=0,g=0,b=0,a=.8},self.borderColor or {r=.4,g=.4,b=.4,a=1}
 local c=L.col
 self:drawRect(0,y,w,h,math.max(.85,bg.a or .8),bg.r or 0,bg.g or 0,bg.b or 0)
 self:drawRect(0,y,3,h,1,c[1],c[2],c[3])
 self:drawRectBorder(0,y,w,h,bc.a or 1,c[1]*.7,c[2]*.7,c[3]*.7)
 local ty=y+pad
 self:drawText(L.head,pad+2,ty,c[1],c[2],c[3],1,UIFont.Small);ty=ty+lh+4
 for _,row in ipairs(L.rows) do
  self:drawText(row[1],pad+2,ty,.85,.85,.85,1,UIFont.Small)
  self:drawTextRight(row[2],w-pad,ty,.45,1,.45,1,UIFont.Small);ty=ty+lh
 end
 if #L.perks>0 then
  ty=ty+5;self:drawRect(pad+2,ty,w-pad*2-2,1,.5,c[1],c[2],c[3])
  self:drawRect(3,ty+1,w-4,h-(ty-y)-2,.22,.55,.40,.08)   -- its own tinted band: the extra bonuses apart from the main ones
  ty=ty+5
  self:drawText(L.phead,pad+2,ty,1,.82,.35,1,UIFont.Small);ty=ty+lh
  for _,row in ipairs(L.perks) do local pc=row[3] or c
   self:drawText(row[1],pad+2,ty,pc[1],pc[2],pc[3],1,UIFont.Small)
   self:drawTextRight(row[2],w-pad,ty,.45,1,.45,1,UIFont.Small);ty=ty+lh
  end
 end
end
-- 1.0.12 (Guns of Marz review): a mod that replaces render after this one without calling it for some items (Guns of
-- Marz for its guns) is wrapped again at game start; the panel is drawn once, by the outermost wrapper (P.depth)
P.mine={}
local function wrap(render)
 local f=function(self,...)
  P.depth=(P.depth or 0)+1
  local okR,errR=pcall(render,self,...)
  P.depth=P.depth-1
  if not okR then error(errR) end
  if P.depth>0 then return end
  if ISContextMenu and ISContextMenu.instance and ISContextMenu.instance.visibleCheck then return end
  if P.broken then return end
  local ok,err=pcall(P.Draw,self)
  if not ok then P.broken=true;print('[SurvivorPDA] forge tooltip off: '..tostring(err)) end
 end
 P.mine[f]=true
 return f
end
local function hook()
 if not ISToolTipInv then return end
 if not ISToolTipInv._PRPGE_FORGE then ISToolTipInv._PRPGE_FORGE=true;ISToolTipInv.render=wrap(ISToolTipInv.render);return end
 if not P.mine[ISToolTipInv.render] then ISToolTipInv.render=wrap(ISToolTipInv.render) end   -- replaced by another mod since
end
P.Rehook=hook
hook()
if Events and Events.OnGameBoot then Events.OnGameBoot.Add(hook) end
if Events and Events.OnGameStart then Events.OnGameStart.Add(hook) end
PRPGE_ForgeTooltip=P
return P
