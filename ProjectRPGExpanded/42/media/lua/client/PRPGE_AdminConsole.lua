-- Survivor PDA: the GAME MASTER console - everything the host / an admin controls, live on the server, in one
-- custom-drawn window: Dashboard (live status, quick actions, every feature), Players (progress, gifts, any item,
-- heal, PDA access), Events (XP events, a mail to everyone, hordes), World (danger stage, difficulty, zombie rules,
-- stage numbers), Mystery Boxes (each box's rewards with icons, an item browser), Traders (what each one sells and
-- buys, with icons) and Settings (every setting as switches and steppers, applied at once).
-- Who: a multiplayer admin (the host of a hosted game is one); in single player only with the Admin panel feature on.
-- Opened with its key (Options > Key Bindings > Survivor PDA, Shift + F7 by default), from the PDA Settings page (the
-- PDA closes) and from the right-click menu of the side panel PDA button.
-- Presentation and requests only: every change goes through the server's own checked commands.
require 'ISUI/ISPanel'
require 'ISUI/ISTextEntryBox'
local S=require 'PRPGE_Settings'
local C=require 'PRPGE_SettingsClient'
local Skin=require 'PRPGE_Skin'
local SP=require 'PRPGE_SettingsPanel'
local A=ISPanel:derive('PRPGE_AdminConsole')
A.SECTIONS={'dashboard','players','events','world','boxes','traders','bank','casino','forge','alife','settings'}   -- 1.0.12: forge   -- 1.0.9: bank; A-LIFE (only with Project A-Life)
A.ALIFE_TEST=false   -- 1.0.11 (user): the A-LIFE test contract section is out of the build (true brings it back)
function A.Sections()
 local okC,C=pcall(require,'PRPGE_Compat');local al=okC and type(C)=='table' and C.Active and C.Active('ProjectALifeNPCs')
 local out={};for _,s in ipairs(A.SECTIONS) do if s~='alife' or (al and A.ALIFE_TEST) then out[#out+1]=s end end;return out
end
A.SEC={dashboard={'AdminSecOverview','Dashboard','TabHome'},players={'AdminSecPlayers','Players','Profession'},events={'AdminSecEvents','Events','XP'},drops={'AdminSecDrops','Drop events','Coin'},tickets={'AdminSecTickets','Event tickets','CZStar'},
 world={'AdminSecDanger','World danger','Danger'},boxes={'AdminSecBoxes','Mystery Boxes','Parcel'},traders={'AdminSecTraders','Traders','Trader'},bank={'AdminSecBank','Bank','Bank'},casino={'AdminSecCasino','Casino','Slots'},forge={'AdminSecForge','Forge','Forge'},alife={'AdminSecALife','A-Life','Survived'},settings={'AdminSecSettings','Settings','Gear'}}
local GREEN={.46,.91,.65};local GOLD={1,.80,.25};local AMBER={1,.62,.25};local RED={1,.36,.30};local BLUE={.45,.75,1}
local STAGE_COL={{.46,.91,.65},{.95,.86,.35},{1,.62,.25},{1,.38,.30},{.88,.22,.30}}
local TIER_COL={Normal={.80,.86,.82},Rare={.40,.70,1},Epic={.75,.45,1},Legendary={1,.70,.22},Mythic={1,.32,.36}}
local TIERS={'Normal','Rare','Epic','Legendary','Mythic'}
local FEATURE_ICON={SkillTreeEnabled='TabTree',TradersEnabled='Trader',MailEnabled='Mail',SurvivorMail='Mail',HordesEnabled='Horde',WorldDangerEnabled='Danger',
 PrestigeEnabled='Prestige',SpecializationsEnabled='Nodes',ActionXPEnabled='XP',BoxSPEnabled='Parcel',AdminPanelEnabled='Server',BankForgeEnabled='Forge',BankForgeBreak='Danger',BankTransferEnabled='Transfer',
 BankEnabled='Bank',PlayerTradeEnabled='Transfer',BankMarketEnabled='Chart',BankBoxShopEnabled='Parcel',BankCasinoEnabled='Slots',BankSlotsEnabled='Slots',   -- 1.0.12
 BankWheelEnabled='CZWheel',BankBlackjackEnabled='CZCards',BankPachinkoEnabled='CZPachinko',BankRouletteEnabled='CZRoulette',BankSoulMendEnabled='Heart',BankPawnEnabled='Pawn',BankPawnEveryDay='Pawn',BankClothForgeEnabled='Forge'}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function now() return (getTimestampMs and getTimestampMs() or 0)/1000 end
local function safe(f,d) local ok,v=pcall(f);if ok and v~=nil then return v end;return d end
local function T(k,fb) local ok,s=pcall(getText,'UI_PRPGE_'..k);if ok and type(s)=='string' and s~='UI_PRPGE_'..k then return s end;return fb end
local function cfg(k) return T('Config_'..k,k) end
local function PS() return require 'PRPGE_PDASettings' end
local function player() return getSpecificPlayer and getSpecificPlayer(0) or nil end
local function clamp(v,a,b) return math.max(a,math.min(b,v)) end
local function inside(x,y,r) return r and x>=r.x and y>=r.y and x<r.x+r.w and y<r.y+r.h end
-- May this player open it: a multiplayer admin; single player only with the Admin panel feature on.
-- Multiplayer (a hosted game too): the server's own answer (the settings snapshot's admin flag, checked by the server on
-- every Get); the server checks every action again. 1.0.8 fix: it no longer also needs the Mystery Box editor's
-- permission, which the PDA and the console reset on every opening (the console closed itself on its first frame).
function A.Allowed()
 if single() then return S.Get('AdminPanelEnabled')==true end
 return C.admin==true
end
----------------------------------------------------------------------------
-- Drawing kit: cards, icons, keys, switches, steppers, chips (every clickable thing is a hit of this frame).
----------------------------------------------------------------------------
local icons={}
function A:icon(name,x,y,s,c,a)
 if not name then return end
 local item=tostring(name):sub(1,5)=='Item_'   -- 1.0.12: an item texture (tickets, Evil Blood / Souls) in its own colours
 if icons[name]==nil then icons[name]=(item and (getTexture(name) or getTexture('media/textures/'..name..'.png'))) or getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_Info'..name..'.png') or false end
 if icons[name] then c=item and {1,1,1} or c or GREEN;self:drawTextureScaled(icons[name],x,y,s,s,a or 1,c[1],c[2],c[3]) end
end
local tm
local function width(s,font) tm=tm or getTextManager();return tm:MeasureStringX(font or UIFont.Small,tostring(s)) end
local function lh(font) tm=tm or getTextManager();return tm:MeasureStringY(font or UIFont.Small,'Ag') end
function A:text(s,x,y,c,font,maxW,a)
 s=tostring(s);font=font or UIFont.Small;c=c or Skin.TEXT
 local w=width(s,font);local sc=(maxW and w>maxW) and maxW/math.max(1,w) or 1
 self:drawTextZoomed(s,x,y,sc,c[1],c[2],c[3],a or 1,font);return w*sc
end
-- text over several lines inside maxW (words from PRPGE_Words: Chinese has no spaces); returns the height
function A:wrap(s,x,y,maxW,c,font,maxLines)
 font=font or UIFont.Small;local ok,W=pcall(require,'PRPGE_Words');local ws,js
 if ok and W.Split then ws,js=W.Split(tostring(s)) else ws={};js={};for w in tostring(s):gmatch('%S+') do ws[#ws+1]=w;js[#js+1]=' '..w end end
 local cur,n='',0;local hh=lh(font)+2
 for i,w in ipairs(ws) do
  local cand=cur=='' and w or cur..(js[i] or (' '..w))   -- js[i]: the separator and the word (PRPGE_Words)
  if cur~='' and width(cand,font)>maxW then self:text(cur,x,y+n*hh,c,font,maxW);n=n+1;cur=w;if maxLines and n>=maxLines then return n*hh end else cur=cand end
 end
 if cur~='' then self:text(cur,x,y+n*hh,c,font,maxW);n=n+1 end
 return n*hh
end
function A:ctext(s,cx,y,c,font,maxW,a) local w=math.min(width(s,font),maxW or 9999);return self:text(s,cx-w/2,y,c,font,maxW,a) end
function A:card(r,title,ic,accent)
 accent=accent or Skin.EDGE
 Skin.Rounded(self,r.x,r.y,r.w,r.h,8,{.020,.050,.036},.96)
 self:drawRectBorder(r.x,r.y,r.w,r.h,.55,accent[1],accent[2],accent[3])
 if title then
  self:icon(ic,r.x+12,r.y+10,lh(UIFont.Medium),accent)
  self:text(title,r.x+(ic and 18+lh(UIFont.Medium) or 14),r.y+10,accent,UIFont.Medium,r.w-60)
  self:drawRect(r.x+12,r.y+16+lh(UIFont.Medium),r.w-24,1,.35,accent[1],accent[2],accent[3])
  return r.y+24+lh(UIFont.Medium)
 end
 return r.y+10
end
function A:hit(r,fn,key,tip,label) local h={r=r,fn=fn,key=key or (tostring(r.x)..':'..tostring(r.y)),tip=tip,label=label};self.hits[#self.hits+1]=h;return inside(self.mx,self.my,r),h end
-- a key: style 'on' (lit), 'gold', 'red', 'dim'
function A:key(r,label,fn,style,ic,tip,key)
 local over=self:hit(r,fn,key or ('k'..(label or '')..r.x..':'..r.y),tip,label)
 local c=style=='gold' and GOLD or style=='red' and RED or style=='blue' and BLUE or GREEN
 local on=style=='on' or style=='gold' or style=='red' or style=='blue'
 Skin.Rounded(self,r.x,r.y,r.w,r.h,6,on and {c[1]*.22,c[2]*.22,c[3]*.22} or (over and {.05,.13,.09} or {.03,.075,.052}),1)
 self:drawRectBorder(r.x,r.y,r.w,r.h,over and 1 or (on and .85 or .40),c[1],c[2],c[3])
 if on then self:drawRect(r.x+6,r.y+r.h-3,r.w-12,2,.9,c[1],c[2],c[3]) end
 local font=r.h>=40 and UIFont.Medium or UIFont.Small
 if ic and label and label~='' then
  local s=math.min(r.h-10,22);local tw=math.min(width(label,font),r.w-s-20);local x0=r.x+(r.w-s-6-tw)/2
  self:icon(ic,x0,r.y+(r.h-s)/2,s,on and c or Skin.MUTED);self:text(label,x0+s+6,r.y+(r.h-lh(font))/2,on and Skin.TEXT or (over and Skin.TEXT or Skin.MUTED),font,r.w-s-20)
 elseif ic then local s=math.min(r.h-8,r.w-8,26);self:icon(ic,r.x+(r.w-s)/2,r.y+(r.h-s)/2,s,on and c or Skin.MUTED)
 else self:ctext(label or '',r.x+r.w/2,r.y+(r.h-lh(font))/2,on and Skin.TEXT or (over and Skin.TEXT or Skin.MUTED),font,r.w-10) end
end
-- a big tile: icon on top, label under it
function A:tile(r,label,ic,fn,style,sub,key)
 local over=self:hit(r,fn,key or ('t'..label..r.x..':'..r.y),nil,label)
 local c=style=='gold' and GOLD or style=='red' and RED or style=='blue' and BLUE or GREEN
 local on=style~=nil and style~='dim'
 Skin.Rounded(self,r.x,r.y,r.w,r.h,8,on and {c[1]*.16,c[2]*.16,c[3]*.16} or (over and {.05,.12,.085} or {.028,.068,.048}),1)
 self:drawRectBorder(r.x,r.y,r.w,r.h,over and 1 or (on and .8 or .35),c[1],c[2],c[3])
 local s=math.floor(math.min(r.h*.42,r.w*.40,46))
 self:icon(ic,r.x+(r.w-s)/2,r.y+10,s,on and c or (over and Skin.TEXT or Skin.MUTED))
 self:ctext(label,r.x+r.w/2,r.y+16+s,on and Skin.TEXT or Skin.MUTED,UIFont.Small,r.w-10)
 if sub then self:ctext(sub,r.x+r.w/2,r.y+18+s+lh(),on and c or Skin.MUTED,UIFont.Small,r.w-10) end
end
-- an ON / OFF switch row
function A:switch(r,label,on,fn,ic,tip)
 local over=self:hit(r,fn,'s'..label,tip,label)
 if over then Skin.Rounded(self,r.x,r.y,r.w,r.h,6,{.05,.12,.085},1) end
 local s=math.min(r.h-8,22)
 if ic then self:icon(ic,r.x+6,r.y+(r.h-s)/2,s,on and GREEN or Skin.MUTED) end
 self:text(label,r.x+(ic and s+14 or 8),r.y+(r.h-lh())/2,on and Skin.TEXT or Skin.MUTED,UIFont.Small,r.w-(ic and s+14 or 8)-72)
 local pw,ph=48,22;local px,py=r.x+r.w-pw-8,r.y+(r.h-ph)/2
 Skin.Rounded(self,px,py,pw,ph,11,on and {.10,.34,.21} or {.10,.10,.10},1)
 self:drawRectBorder(px,py,pw,ph,.8,on and GREEN[1] or .4,on and GREEN[2] or .4,on and GREEN[3] or .4)
 local kx=on and px+pw-ph+2 or px+2;Skin.Rounded(self,kx,py+2,ph-4,ph-4,9,on and GREEN or {.55,.55,.55},1)
end
-- a value with - and + (shift-click: ten steps)
-- typed: {get=fn, set=fn(n), min, max, decimal} - the number can also be typed (1.0.10: click it, type, Enter)
function A:stepper(r,value,minus,plus,col,typed)
 local b=math.min(r.h,30)
 self:key({x=r.x,y=r.y,w=b,h=r.h},'-',minus,nil,nil,nil,'m'..r.x..':'..r.y)
 self:key({x=r.x+r.w-b,y=r.y,w=b,h=r.h},'+',plus,nil,nil,nil,'p'..r.x..':'..r.y)
 local mid={x=r.x+b+3,y=r.y,w=r.w-2*b-6,h=r.h};local id=tostring(math.floor(r.x))..':'..tostring(math.floor(r.y))
 if typed and self.edit and self.edit.id==id then
  local e=self:field('num_'..id,mid.x,mid.y+math.max(0,(mid.h-26)/2),mid.w,26,'')
  if not self.edit.e then
   self.edit.e=e;self.edit.typed=typed;local v=tonumber(typed.get()) or 0
   e:setText(typed.decimal and tostring(math.floor(v*100+.5)/100) or tostring(math.floor(v+.5)))
   e.onCommandEntered=function() if A.instance then A.instance:commitEdit() end end
   pcall(function() e:focus() end)
  end
  return
 end
 local over=typed and self:hit(mid,function() self:commitEdit();self.edit={id=id} end,'e'..id,nil)
 Skin.Rounded(self,mid.x,mid.y,mid.w,mid.h,5,over and {.03,.08,.06} or {.015,.04,.03},1)
 if over then self:drawRectBorder(mid.x,mid.y,mid.w,mid.h,.6,(col or GOLD)[1],(col or GOLD)[2],(col or GOLD)[3]) end
 self:ctext(value,r.x+r.w/2,r.y+(r.h-lh())/2,col or Skin.IVORY,UIFont.Small,r.w-2*b-10)
end
-- the typed number: read, limited like a step, given to its setter; the box goes away
function A:commitEdit()
 local ed=self.edit;self.edit=nil
 if not (ed and ed.e and ed.typed) then return end
 local s=tostring(ed.e:getText() or ''):gsub(',','.'):gsub('[^%d%.%-]','')
 local n=tonumber(s)
 if n and n==n then
  local t=ed.typed;if t.min then n=math.max(t.min,n) end;if t.max then n=math.min(t.max,n) end
  if t.decimal then n=math.floor(n*100+.5)/100 else n=math.floor(n+.5) end
  pcall(t.set,n)
 end
 if ed.e.setVisible then ed.e:setVisible(false) end
 if ed.e.unfocus then pcall(function() ed.e:unfocus() end) end
end
function A:chip(x,y,label,c,fn,key)
 local w=width(label)+20;local r={x=x,y=y,w=w,h=24}
 local over=fn and self:hit(r,fn,key or ('c'..label..x..':'..y),nil,label)
 Skin.Rounded(self,x,y,w,24,12,{c[1]*.18,c[2]*.18,c[3]*.18},1);self:drawRectBorder(x,y,w,24,over and 1 or .7,c[1],c[2],c[3])
 self:text(label,x+10,y+(24-lh())/2,c,UIFont.Small);return w
end
local function shift() return isKeyDown and Keyboard and Keyboard.KEY_LSHIFT and isKeyDown(Keyboard.KEY_LSHIFT) end
-- 1.0.8 (player request: Mystery Box chances like 0.01): Ctrl = 0.01, Alt = 0.1, Shift = 5, plain = 0.5
local function down(k) return isKeyDown and Keyboard and Keyboard[k] and isKeyDown(Keyboard[k]) end
local function chanceStep() if down('KEY_LCONTROL') or down('KEY_RCONTROL') then return .01 end;if down('KEY_LMENU') or down('KEY_RMENU') then return .1 end;return shift() and 5 or .5 end
----------------------------------------------------------------------------
-- Text fields (search, messages, custom numbers): real game text boxes, shown where the section places them.
----------------------------------------------------------------------------
function A:field(id,x,y,w,h,initial)
 local e=self.fields[id]
 if not e then e=ISTextEntryBox:new(tostring(initial or ''),x,y,w,h or 26);e:initialise();e:instantiate();self:addChild(e);self.fields[id]=e end
 e:setX(x);e:setY(y);e:setWidth(w);if e.setVisible then e:setVisible(true) end;self.placed[id]=true;return e
end
function A:value(id,default) local e=self.fields[id];local v=e and e:getText();if v==nil or v=='' then return default end;return v end
----------------------------------------------------------------------------
-- Settings: one draft, every change sent at once (a burst of steps goes as one request).
----------------------------------------------------------------------------
-- 1.0.10: only what changed is sent (the server merges it onto its current values); what was sent stays on screen
-- until the server's new copy has it, so a value never jumps back while the answer is on its way
function A:set(key,value) self.draft[key]=value;self.pending=self.pending or {};self.pending[key]=value;self.applyAt=now()+.45 end
function A:flush()
 if not self.applyAt or now()<self.applyAt then return end
 self.applyAt=nil
 local send,any={},false
 for k,v in pairs(self.pending or {}) do
  local d=S.BY_KEY[k]
  if d and S.Valid(d,v) then send[k]=v;any=true else self.status=T('ConfigInvalid','Invalid value: ')..cfg(k) end
 end
 self.pending={}
 if not any then return end
 self.sent=self.sent or {};local t=now();for k,v in pairs(send) do self.sent[k]={v=v,at=t} end
 C.message=nil;self.status=nil;C.Request(self.player,'Apply',{revision=S.revision,values=send,changed=true})
end
-- the server's values (a new copy, or the sent ones given up after 3 s), with what is still on its way on top
function A:resync()
 local t=now();local gone=false
 for k,e in pairs(self.sent or {}) do if t-e.at>3 or S.Same(S.Raw(k),e.v) then self.sent[k]=nil;gone=true end end
 if not (C.ready and (S.revision~=self.seenRev or gone)) then return end
 self.seenRev=S.revision
 local d=S.Snapshot()
 for k,e in pairs(self.sent or {}) do d[k]=e.v end
 for k,v in pairs(self.pending or {}) do d[k]=v end
 self.draft=d
end
local function stepOf(d)
 local span=(d.max or 100)-(d.min or 0)
 if d.decimal then return span<=5 and .05 or span<=50 and .5 or 1 end
 return span<=20 and 1 or span<=200 and 1 or span<=2000 and 5 or 50
end
function A:settingRow(d,r)
 local v=self.draft[d.key]
 if type(d.default)=='boolean' then
  self:switch(r,cfg(d.key),v==true,function() self:set(d.key,not (v==true)) end,FEATURE_ICON[d.key],d.key)
  return
 end
 local over=self:hit({x=r.x,y=r.y,w=r.w*.5,h=r.h},function() end,'l'..d.key,d.key)
 self:text(cfg(d.key),r.x+8,r.y+(r.h-lh())/2,Skin.TEXT,UIFont.Small,r.w*.55-12)
 local sr={x=r.x+r.w*.55,y=r.y+3,w=r.w*.45-8,h=r.h-6}
 if d.choices then
  local L=require 'PRPGE_Localization'
  local cur=math.floor(tonumber(v) or d.default)
  local function cyc(dir)
   local x=cur
   if d.order then local k=1;for j,o in ipairs(d.order) do if o==x then k=j end end;x=d.order[PRPGE_Wrap(k+dir,#d.order)]
   else x=x+dir;if x>d.max then x=d.min elseif x<d.min then x=d.max end end
   self:set(d.key,x)
  end
  self:stepper(sr,L.Get(d.choices[cur-d.min+1] or tostring(cur)),function() cyc(-1) end,function() cyc(1) end,BLUE)
 else
  local st=stepOf(d);local n=tonumber(v) or d.default
  local function add(k) local x=clamp(n+k*st*(shift() and 10 or 1),d.min,d.max);if not d.decimal then x=math.floor(x+.5) else x=math.floor(x*100+.5)/100 end;self:set(d.key,x) end
  self:stepper(sr,SP.Show(n),function() add(-1) end,function() add(1) end,nil,{get=function() return n end,set=function(x) self:set(d.key,x) end,min=d.min,max=d.max,decimal=d.decimal})
 end
end
function A:defsFor(groups)
 local custom=math.floor(tonumber(self.draft.WorldDangerDifficulty) or 2)==6
 local out={}
 for _,g in ipairs(groups) do for _,d in ipairs(S.DEFS) do if d.group==g and d.panel~=false and (custom or not d.custom) then out[#out+1]=d end end end
 return out
end
-- a scrolling list of rows inside r (mouse wheel over it)
function A:list(id,r,n,rowH,draw)
 self.wheel[#self.wheel+1]={r=r,id=id,n=n,rowH=rowH}
 local per=math.max(1,math.floor(r.h/rowH));local top=clamp(self.scroll[id] or 0,0,math.max(0,n-per));self.scroll[id]=top
 for i=top+1,math.min(n,top+per) do draw(i,{x=r.x,y=r.y+(i-top-1)*rowH,w=r.w-10,h=rowH-4}) end
 if n>per then
  local bh=math.max(20,r.h*per/n);local by=r.y+(r.h-bh)*top/math.max(1,n-per)
  self:drawRect(r.x+r.w-5,r.y,3,r.h,.25,Skin.EDGE[1],Skin.EDGE[2],Skin.EDGE[3]);self:drawRect(r.x+r.w-5,by,3,bh,.9,GREEN[1],GREEN[2],GREEN[3])
 end
end
----------------------------------------------------------------------------
-- Items: every item the game knows (name, type, category), icons through the trader client.
----------------------------------------------------------------------------
local items,cats
function A.Items()
 if items then return items,cats end
 items={};local count={}
 if getScriptManager then pcall(function()
  local list=getScriptManager():getAllItems()
  for i=0,list:size()-1 do
   local it=list:get(i);local full=it:getFullName()
   local hidden=it.isHidden and it:isHidden()
   if full and not hidden then
    local cat=safe(function() return it:getDisplayCategory() end,'Item') or 'Item'
    local name=it:getDisplayName() or full
    items[#items+1]={full=full,name=name,cat=cat,low=(tostring(name)..' '..tostring(full)):lower()};count[cat]=(count[cat] or 0)+1
   end
  end
 end) end
 table.sort(items,function(a,b) return a.name<b.name end)
 cats={};for c,n in pairs(count) do cats[#cats+1]={id=c,n=n} end;table.sort(cats,function(a,b) return a.n>b.n end)
 return items,cats
end
local function catName(c) local ok,s=pcall(getText,'IGUI_ItemCat_'..tostring(c));if ok and type(s)=='string' and s~='IGUI_ItemCat_'..tostring(c) then return s end;return tostring(c) end
local function icon(full) local ok,TC=pcall(require,'PRPGE_TradersClient');return ok and type(TC)=='table' and TC.ItemIcon and safe(function() return TC.ItemIcon(full) end) or nil end
function A:itemIcon(full,x,y,s)
 local tex=icon(full)
 if tex then local ok,TC=pcall(require,'PRPGE_TradersClient');if ok and TC.DrawIcon then pcall(TC.DrawIcon,self,tex,x,y,s,1) else self:drawTextureScaled(tex,x,y,s,s,1,1,1,1) end
 else self:icon('Parcel',x+s*.15,y+s*.15,s*.7,Skin.MUTED) end
end
local function itemName(full)
 local ok,U=pcall(require,'PRPGE_TraderPoolUI');if ok and type(U)=='table' and U.ItemName then return U.ItemName(full) end;return full
end
-- the item browser: search, category chips, a grid of icons; pick(full) on a click
function A:browser(id,r,pick,title)
 local y=self:card(r,title or T('AdminItems','Items'),'Parcel')
 self:field(id..'_q',r.x+12,y,r.w-24,26,'')
 local q=tostring(self:value(id..'_q','')):lower():gsub('^%s+',''):gsub('%s+$','')
 y=y+32
 local all,cl=A.Items();local cat=self.cat[id]
 local x=r.x+12
 x=x+self:chip(x,y,T('AdminCatAll','All'),cat==nil and GOLD or Skin.MUTED,function() self.cat[id]=nil;self.scroll[id]=0 end,id..'call')+4
 local rowY=y
 for i=1,math.min(#cl,14) do
  local c=cl[i];local lbl=catName(c.id);local w=width(lbl)+20
  if x+w>r.x+r.w-12 then x=r.x+12;rowY=rowY+28;if rowY>y+28 then break end end
  x=x+self:chip(x,rowY,lbl,cat==c.id and GOLD or Skin.MUTED,function() self.cat[id]=c.id;self.scroll[id]=0 end,id..'c'..c.id)+4
 end
 y=rowY+32
 if q~=self.lastQ[id] or cat~=self.lastCat[id] then
  local out={}
  for _,e in ipairs(all) do if (cat==nil or e.cat==cat) and (#q<2 or e.low:find(q,1,true)) then out[#out+1]=e end end
  self.found[id]=out;self.lastQ[id]=q;self.lastCat[id]=cat;self.scroll[id]=0
 end
 local found=self.found[id] or {}
 local cell=72;local cols=math.max(1,math.floor((r.w-24)/cell))
 local area={x=r.x+12,y=y,w=r.w-14,h=r.y+r.h-y-30}
 self:text(string.format('%d',#found)..' '..T('AdminFound','found'),r.x+12,r.y+r.h-24,Skin.MUTED)
 local rows=math.ceil(#found/cols)
 self:list(id,area,rows,cell,function(row,rr)
  for c=1,cols do
   local e=found[(row-1)*cols+c];if not e then break end
   local cr={x=rr.x+(c-1)*cell,y=rr.y,w=cell-4,h=cell-4}
   local over=self:hit(cr,function() pick(e.full) end,id..'i'..e.full,e.name..'  -  '..e.full)
   Skin.Rounded(self,cr.x,cr.y,cr.w,cr.h,6,over and {.07,.17,.12} or {.03,.07,.05},1)
   self:drawRectBorder(cr.x,cr.y,cr.w,cr.h,over and 1 or .3,GREEN[1],GREEN[2],GREEN[3])
   self:itemIcon(e.full,cr.x+(cr.w-40)/2,cr.y+5,40)
   self:ctext(e.name,cr.x+cr.w/2,cr.y+cr.h-lh()-2,over and Skin.TEXT or Skin.MUTED,UIFont.Small,cr.w-6)
  end
 end)
end
----------------------------------------------------------------------------
-- Sections.
----------------------------------------------------------------------------
local function boost() return safe(function() return require 'PRPGE_XPBoostClient' end) end
local function admin(cmd,args) PS().Admin(cmd,args or {}) end
function A.Status()
 local D=safe(function() return require 'PRPGE_DangerForce' end)
 local st={}
 local names=safe(function() return PS().Players() end,{});local n=0;for _,x in ipairs(names) do if x~='*' then n=n+1 end end
 st.players=math.max(1,n)
 if D and safe(D.enabled,false) then
  st.stage=safe(D.stage,1);st.forced=safe(D.forcedStage);local hours=safe(function() return D.worldHours() end,0);st.day=math.floor(hours/24)+1
  local per=safe(D.daysPerStage,30);st.per=per
  st.left=(not st.forced and st.stage<5) and math.max(0,math.ceil(per-((hours/24)%per))) or nil
 end
 return st
end
A.DRAW={}
A.DRAW.dashboard=function(self,r)
 local st=A.Status();local B=boost();local xp=B and B.Active()
 local gap=12;local cw=math.floor((r.w-3*gap)/4);local ch=118
 local function stat(i,title,ic,big,sub,col,fn)
  local cr={x=r.x+(i-1)*(cw+gap),y=r.y,w=cw,h=ch};local over=fn and self:hit(cr,fn,'stat'..i)
  self:card(cr,nil,nil,col);if over then self:drawRectBorder(cr.x,cr.y,cr.w,cr.h,1,col[1],col[2],col[3]) end
  self:icon(ic,cr.x+14,cr.y+14,40,col);self:text(title,cr.x+64,cr.y+16,Skin.MUTED,UIFont.Small,cw-74)
  self:text(big,cr.x+64,cr.y+34,col,UIFont.Large,cw-74);self:text(sub or '',cr.x+14,cr.y+ch-28,Skin.MUTED,UIFont.Small,cw-28)
 end
 stat(1,T('AdminOnline','Players online'),'Profession',tostring(st.players),single() and T('SetSingleplayer','Single player') or T('SetMultiplayer','Multiplayer'),GREEN,function() self:go('players') end)
 local sc=st.stage and STAGE_COL[clamp(st.stage,1,5)] or Skin.MUTED
 stat(2,T('AdminStage','World danger'),'Danger',st.stage and (T('AdminStageN','Stage')..' '..st.stage) or T('Off','OFF'),st.stage and (st.forced and T('AdminFixed','fixed by an admin') or (st.left and string.format(T('AdminNextIn','next in %s days'),st.left) or T('AdminTopStage','highest stage'))) or '',sc,function() self:go('world') end)
 stat(3,T('AdminSecXP','XP event'),'XP',xp and ('x'..B.FmtMult(B.state.mult)) or T('Off','OFF'),xp and B.Clock(B.Remaining()) or T('AdminXPNone','No XP event running.'),xp and GOLD or Skin.MUTED,function() self:go('events') end)
 stat(4,T('AdminWorldDay','World day'),'Calendar',tostring(st.day or 1),T('AdminLive','Changes apply to the whole server at once.'),BLUE)
 local y=r.y+ch+gap
 local qr={x=r.x,y=y,w=r.w,h=150};local qy=self:card(qr,T('AdminQuick','Quick actions'),'Timer',GOLD)
 local q={{T('AdminQuickXP2','XP x2 for 1 h'),'XP','gold',function() admin('XPBoost',{mult=2,minutes=60}) end},
  {T('AdminQuickBoxAll','A box for everyone'),'Parcel','blue',function() PS().admin.target='*';admin('GiveBox',{tier='Rare'}) end},
  {T('AdminQuickHunt','Box hunt for 1 h'),'Parcel','blue',function() admin('BoxHunt',{chance=5,minutes=60}) end},
  {T('AdminQuickHealAll','Heal everyone'),'Heart',nil,function() PS().admin.target='*';admin('Heal',{}) end},
  {T('AdminQuickHorde','Start a horde'),'Horde','red',function() admin('StartHorde',{}) end},
  {T('AdminQuickEndHorde','End the horde'),'Horde',nil,function() admin('EndHorde',{}) end},
  {T('AdminQuickMail','Mail everyone'),'Mail',nil,function() self:go('events') end}}
 local tw=math.floor((qr.w-24-(#q-1)*10)/#q)
 for i,a in ipairs(q) do self:tile({x=qr.x+12+(i-1)*(tw+10),y=qy,w=tw,h=qr.y+qr.h-qy-12},a[1],a[2],a[4],a[3]) end
 y=y+qr.h+gap
 local fr={x=r.x,y=y,w=r.w,h=r.y+r.h-y};local fy=self:card(fr,T('GroupFeatures','Features'),'Gear')
 local feats=self:defsFor({'Features'});local cols=4;local fw=math.floor((fr.w-24-(cols-1)*10)/cols)
 for i,d in ipairs(feats) do
  local cx=fr.x+12+((i-1)%cols)*(fw+10);local cy=fy+math.floor((i-1)/cols)*40
  if type(d.default)=='boolean' then self:switch({x=cx,y=cy,w=fw,h=36},cfg(d.key),self.draft[d.key]==true,function() self:set(d.key,not (self.draft[d.key]==true)) end,FEATURE_ICON[d.key],d.key)
  else self:settingRow(d,{x=cx,y=cy,w=fw,h=36}) end
 end
end
A.DRAW.players=function(self,r)
 local P=PS();local names=P.Players();local who=P.Target()
 local lw=260;local lr={x=r.x,y=r.y,w=lw,h=r.h}
 local ly=self:card(lr,T('AdminSecPlayers','Players'),'Profession')
 self:list('players',{x=lr.x+10,y=ly,w=lr.w-14,h=lr.y+lr.h-ly-10},#names,48,function(i,rr)
  local n=names[i];local sel=n==who
  local over=self:hit(rr,function() P.admin.target=n end,'pl'..n)
  Skin.Rounded(self,rr.x,rr.y,rr.w,rr.h,6,sel and {.08,.22,.15} or (over and {.05,.12,.085} or {.025,.06,.045}),1)
  self:drawRectBorder(rr.x,rr.y,rr.w,rr.h,sel and .9 or .3,GREEN[1],GREEN[2],GREEN[3])
  self:icon(n=='*' and 'Server' or 'Profession',rr.x+8,rr.y+(rr.h-28)/2,28,sel and GOLD or GREEN)
  self:text(P.TargetName(n),rr.x+44,rr.y+(rr.h-lh(UIFont.Medium))/2,sel and Skin.IVORY or Skin.TEXT,UIFont.Medium,rr.w-52)
 end)
 local x=r.x+lw+12;local mw=r.w-lw-12-330
 local mr={x=x,y=r.y,w=mw,h=r.h};local y=self:card(mr,P.TargetName(who),who=='*' and 'Server' or 'Profession',GOLD)
 local rows=P.AdminRows();local function row(id) for _,v in ipairs(rows) do if v.id==id then return v end end end
 local function group(title,ic,keys,col)
  self:icon(ic,mr.x+14,y+2,20,col or GREEN);self:text(title,mr.x+40,y+3,col or GREEN,UIFont.Small,mw-60);y=y+26
  local n=#keys;local kw=math.floor((mw-28-(n-1)*6)/n)
  for i,k in ipairs(keys) do self:key({x=mr.x+14+(i-1)*(kw+6),y=y,w=kw,h=34},k[1],k[2],k[3],k.icon,k.tip,k.tip and ('tab'..i) or nil) end
  y=y+44
 end
 local sp,xpr,rp,box=row('sp'),row('xp'),row('rp'),row('box')
 group(sp.label,'SP',sp.keys);group(xpr.label,'XP',xpr.keys)
 local wipe=P.WipeKeys()[1]
 group(T('AdminCare','Care and progress'),'Heart',{{T('AdminHeal','Heal'),function() admin('Heal',{}) end,'on'},{rp.label..' +1',rp.keys[1][2]},{wipe[1],wipe[2],wipe[3] and 'red' or nil}})

 -- 1.0.12 (user: "easy give money to players, all"): money to the survivor picked, or to everyone online - into the
 -- bank account when it is opened, else cash (the switch: as cash always)
 self.moneyHow=self.moneyHow or 'bank';self.moneyN=self.moneyN or 2500
 local function usd(n) local s=tostring(math.floor(n));local out='';while #s>3 do out=','..s:sub(-3)..out;s=s:sub(1,-4) end;return '$'..s..out end
 local mk={}
 for _,v in ipairs({100,1000,5000,10000}) do mk[#mk+1]={'+'..usd(v),function() admin('GiveMoney',{n=v,how=self.moneyHow});self.status='+'..usd(v)..' -> '..P.TargetName(who) end,'on',icon='Coin'} end
 local bank=self.moneyHow=='bank'
 mk[#mk+1]={bank and T('AdminMoneyBank','Into the bank') or T('AdminMoneyCash','As cash'),function() self.moneyHow=bank and 'cash' or 'bank' end,'gold',icon=bank and 'Bank' or 'Coin',
  tip=T('AdminMoneyTip','Into the bank: the survivor\'s opened bank account (else cash). As cash: bills in the inventory, at most $20,000 a time.')}
 group(T('AdminMoney','Money'),'Coin',mk,GREEN)
 y=y-6
 self:stepper({x=mr.x+14,y=y,w=230,h=32},usd(self.moneyN),function() self.moneyN=math.max(1,self.moneyN-(shift() and 1000 or 100)) end,function() self.moneyN=math.min(1000000,self.moneyN+(shift() and 1000 or 100)) end,GREEN,
  {get=function() return self.moneyN end,set=function(x) self.moneyN=math.max(1,math.min(1000000,math.floor(x))) end,min=1,max=1000000})
 self:key({x=mr.x+254,y=y,w=mw-268,h=32},T('AdminMoneyGive','Give')..' '..usd(self.moneyN),function() admin('GiveMoney',{n=self.moneyN,how=self.moneyHow});self.status='+'..usd(self.moneyN)..' -> '..P.TargetName(who) end,'on','Coin',nil,'moneyGive')
 y=y+44
 -- present mode: boxes and items go into a gift basket sent as a SURVIVOR.NET mail
 local BOXT={Normal='RPGSkillTree.Randombox_Normal',Rare='RPGSkillTree.Randombox_Rare',Legendary='RPGSkillTree.Randombox_Legendary'}
 self.basket=self.basket or {}
 local function addBasket(full,n) for _,g in ipairs(self.basket) do if g.t==full then g.n=math.min(50,g.n+n);return end end;if #self.basket<12 then self.basket[#self.basket+1]={t=full,n=n} end end
 if self.giftMode then
  local bk={};for _,tier in ipairs({'Normal','Rare','Legendary'}) do bk[#bk+1]={T('Admin'..tier,tier),function() addBasket(BOXT[tier],1) end,nil,icon='Parcel'} end
  group(box.label..'  ('..T('AdminToBasket','into the present')..')','Parcel',bk,BLUE)
 else group(box.label,'Parcel',box.keys,BLUE) end
 local Access=require 'PRPGE_PDAAccess';local keys={}
 local net=P.TargetValue('PDAEnabled')
 self:switch({x=mr.x+10,y=y,w=mw-20,h=38},T('AdminPDA','PDA network'),net,function() admin('SetPDA',{on=not net}) end,'NoLink');y=y+46
 for _,id in ipairs(Access.TAB_ORDER) do if not (Access.Removed and Access.Removed(id)) then
  local k=Access.TAB_KEYS[id];local on=P.TargetValue(k)
  keys[#keys+1]={'',function() admin('SetTab',{tab=id,on=not on}) end,on and 'on' or 'dim',icon=Access.TAB_ICON[id],tip=cfg(k)..': '..(on and T('On','ON') or T('Off','OFF'))}
 end end
 group(T('AdminTabs','Tabs'),'Device',keys)
 -- any item to the target
 local gr={x=r.x+r.w-320,y=r.y,w=320,h=r.h}
 self.giveN=self.giveN or 1
 self:key({x=gr.x,y=gr.y,w=156,h=32},T('AdminModeNow','Into the inventory'),function() self.giftMode=false end,not self.giftMode and 'on' or nil,'Parcel',nil,'modeNow')
 self:key({x=gr.x+164,y=gr.y,w=156,h=32},T('AdminModeGift','As a present'),function() self.giftMode=true end,self.giftMode and 'gold' or nil,'Mail',nil,'modeGift')
 local bh=self.giftMode and 236 or 50
 self:browser('give',{x=gr.x,y=gr.y+40,w=gr.w,h=gr.h-40-bh},function(full)
  if self.giftMode then addBasket(full,self.giveN);return end
  admin('GiveItem',{item=full,count=self.giveN});self.status=itemName(full)..' x'..self.giveN..' -> '..P.TargetName(who) end,T('AdminGive','Give an item'))
 if self.giftMode then
  local py=gr.y+gr.h-bh+44
  self:text(T('AdminPresent','The present'),gr.x+4,py,GOLD,UIFont.Small);py=py+22
  for i,g in ipairs(self.basket) do
   local cx=gr.x+((i-1)%6)*53;local cy=py+math.floor((i-1)/6)*50
   local cr={x=cx,y=cy,w=48,h=46};local over=self:hit(cr,function() table.remove(self.basket,i) end,'bk'..i,itemName(g.t)..' x'..g.n..'  (X)')
   Skin.Rounded(self,cr.x,cr.y,cr.w,cr.h,6,over and {.20,.06,.05} or {.10,.08,.02},1);self:drawRectBorder(cr.x,cr.y,cr.w,cr.h,.8,GOLD[1],GOLD[2],GOLD[3])
   self:itemIcon(g.t,cr.x+6,cr.y+2,32);self:text('x'..g.n,cr.x+4,cr.y+cr.h-16,GOLD,UIFont.Small,cr.w-6)
  end
  if #self.basket==0 then self:text(T('AdminPresentEmpty','Pick items or boxes to put them in.'),gr.x+4,py+8,Skin.MUTED,UIFont.Small,gr.w-8) end
  py=gr.y+gr.h-bh+170
  self:field('giftNote',gr.x,py,gr.w,26,'')
  self:key({x=gr.x,y=py+32,w=gr.w,h=34},T('AdminPresentSend','Send the present'),function()
   if #self.basket==0 then self.status=T('AdminPresentEmpty','Pick items or boxes to put them in.');return end
   admin('SendPresent',{items=self.basket,note=self:value('giftNote','')});self.status=T('AdminPresentSent','Present sent.')..' -> '..P.TargetName(who);self.basket={}
   if self.fields.giftNote then self.fields.giftNote:setText('') end
  end,'gold','Mail')
 end
 local sy=self.giftMode and gr.y+gr.h-bh+6 or gr.y+gr.h-42
 self:text(T('AdminCount','Amount'),gr.x+12,sy+6,Skin.MUTED)
 self:stepper({x=gr.x+gr.w-170,y=sy,w=158,h=30},tostring(self.giveN),function() self.giveN=math.max(1,self.giveN-(shift() and 10 or 1)) end,function() self.giveN=math.min(100,self.giveN+(shift() and 10 or 1)) end,nil,
  {get=function() return self.giveN end,set=function(x) self.giveN=x end,min=1,max=100})
end
A.DRAW.events_xp=function(self,r)   -- 1.0.12: the first tab of the Events section
 local B=boost();local on=B and B.Active()
 local half=math.floor((r.w-12)/2)
 local xr={x=r.x,y=r.y,w=half,h=math.max(math.floor(r.h*.58),356)};local y=self:card(xr,T('AdminSecXP','XP event'),'XP',GOLD)   -- 1.0.12: under the tabs
 local pulse=.6+.4*math.sin(now()*3)
 Skin.Rounded(self,xr.x+14,y,xr.w-28,74,8,on and {.20*pulse,.15*pulse,.03} or {.03,.06,.045},1)
 self:drawRectBorder(xr.x+14,y,xr.w-28,74,on and 1 or .3,GOLD[1],GOLD[2],GOLD[3])
 if on then
  self:ctext('x'..B.FmtMult(B.state.mult)..'   '..B.Clock(B.Remaining()),xr.x+xr.w/2,y+10,GOLD,UIFont.Large,xr.w-40)
  self:ctext(T('AdminXPRunning','Every XP reward is multiplied for everyone right now.'),xr.x+xr.w/2,y+48,Skin.TEXT,UIFont.Small,xr.w-40)
 else self:ctext(T('AdminXPNone','No XP event running.'),xr.x+xr.w/2,y+26,Skin.MUTED,UIFont.Medium,xr.w-40) end
 y=y+88
 self.xpM=self.xpM or 1.5;self.xpT=self.xpT or 60
 self:text(T('AdminXPMult','Multiplier'),xr.x+14,y+4,Skin.MUTED);y=y+24
 local x=xr.x+14
 for _,m in ipairs({1.5,2,3,5}) do x=x+self:chip(x,y,'x'..(B and B.FmtMult(m) or m),self.xpM==m and GOLD or Skin.MUTED,function() self.xpM=m end,'xm'..m)+6 end
 self:stepper({x=xr.x+xr.w-174,y=y-3,w=160,h=30},'x'..(B and B.FmtMult(self.xpM) or self.xpM),function() self.xpM=math.max(1.1,math.floor((self.xpM-.1)*10+.5)/10) end,function() self.xpM=math.min(10,math.floor((self.xpM+.1)*10+.5)/10) end,GOLD,
  {get=function() return self.xpM end,set=function(x) self.xpM=math.floor(x*10+.5)/10 end,min=1.1,max=10,decimal=true})
 y=y+40
 self:text(T('AdminXPMinutes','Duration (real minutes)'),xr.x+14,y+4,Skin.MUTED);y=y+24;x=xr.x+14
 for _,m in ipairs({15,30,60,120,360,1440}) do x=x+self:chip(x,y,B and B.Duration(m) or tostring(m),self.xpT==m and GOLD or Skin.MUTED,function() self.xpT=m end,'xt'..m)+6 end
 y=y+34
 self:stepper({x=xr.x+14,y=y,w=200,h=30},B and B.Duration(self.xpT) or tostring(self.xpT),function() self.xpT=math.max(1,self.xpT-(shift() and 60 or 5)) end,function() self.xpT=math.min(10080,self.xpT+(shift() and 60 or 5)) end,GOLD,
  {get=function() return self.xpT end,set=function(x) self.xpT=x end,min=1,max=10080})   -- typed in minutes
 y=y+46
 local bw=math.floor((xr.w-40)/2)
 self:key({x=xr.x+14,y=y,w=bw,h=44},T('AdminXPStart','Start the XP event'),function() admin('XPBoost',{mult=self.xpM,minutes=self.xpT}) end,'gold','XP')
 self:key({x=xr.x+26+bw,y=y,w=bw,h=44},T('AdminXPEnd','End it now'),function() admin('XPBoostEnd',{}) end,on and 'red' or nil,'Timer')
 -- the Mystery Box hunt: every kill of every survivor can drop a box for a while
 local hb=B and B.HuntActive()
 local hr2={x=r.x,y=xr.y+xr.h+12,w=half,h=r.y+r.h-xr.y-xr.h-12};local hy=self:card(hr2,T('AdminHunt','Mystery Box hunt'),'Parcel',BLUE)
 if hb then self:text(string.format(T('AdminHuntRunning','Running: %s per kill - %s left'),B.FmtMult(B.hunt.chance)..'%',B.Clock(B.HuntRemaining())),hr2.x+14,hy,BLUE,UIFont.Medium,hr2.w-28)
 else self:text(T('AdminHuntNone','No box hunt running.'),hr2.x+14,hy,Skin.MUTED,UIFont.Medium,hr2.w-28) end
 hy=hy+30;hy=hy+self:wrap(T('AdminHuntInfo','Every kill of every survivor can drop a Mystery Box, also without the Mystery Box node.'),hr2.x+14,hy,hr2.w-28,Skin.MUTED,UIFont.Small,2)+8
 do local okB,Bx=pcall(require,'RPG_Client_BoxAdminUI');local cat=okB and type(Bx)=='table' and Bx.catalog or {};local n=0;for _,b in ipairs(cat) do if b.hunt~=false then n=n+1 end end   -- 1.0.9
  if #cat>0 then self:text(string.format(T('AdminHuntBoxes','Boxes in the hunt: %s of %s (choose them in Mystery Boxes)'),tostring(n),tostring(#cat)),hr2.x+14,hy,n>0 and BLUE or RED,UIFont.Small,hr2.w-28);hy=hy+lh()+8 end end
 self.huntC=self.huntC or 5;self.huntT=self.huntT or 60
 local x2=hr2.x+14
 for _,c in ipairs({2,5,10,25}) do x2=x2+self:chip(x2,hy,c..'%',self.huntC==c and BLUE or Skin.MUTED,function() self.huntC=c end,'hc'..c)+6 end
 x2=x2+14
 for _,m in ipairs({30,60,120,360}) do x2=x2+self:chip(x2,hy,B and B.Duration(m) or tostring(m),self.huntT==m and BLUE or Skin.MUTED,function() self.huntT=m end,'ht'..m)+6 end
 hy=hy+36
 self:key({x=hr2.x+14,y=hy,w=bw,h=42},T('AdminHuntStart','Start the box hunt'),function() admin('BoxHunt',{chance=self.huntC,minutes=self.huntT}) end,'blue','Parcel')
 self:key({x=hr2.x+26+bw,y=hy,w=bw,h=42},T('AdminHuntEnd','End the hunt'),function() admin('BoxHuntEnd',{}) end,hb and 'red' or nil,'Timer')
 -- a mail to every survivor, and the horde
 local mr={x=r.x+half+12,y=r.y,w=r.w-half-12,h=math.floor(r.h*.62)};local my=self:card(mr,T('AdminMail','Message to every survivor'),'Mail',BLUE)
 self:text(T('MailSubject','Subject'),mr.x+14,my+4,Skin.MUTED);self:field('mailS',mr.x+110,my,mr.w-124,26,'');my=my+34
 self:text(T('AdminMessage','Message'),mr.x+14,my+4,Skin.MUTED);self:field('mailB',mr.x+110,my,mr.w-124,26,'');my=my+40
 self:text(T('AdminMailHint','It arrives in every PDA inbox as a SURVIVOR.NET announcement.'),mr.x+14,my,Skin.MUTED,UIFont.Small,mr.w-28);my=my+28
 self:key({x=mr.x+14,y=my,w=mr.w-28,h=44},T('AdminMailSend','Send to everyone'),function()
  local s,b=self:value('mailS',''),self:value('mailB','')
  if s=='' and b=='' then self.status=T('AdminMailEmpty','Write a subject or a message first.');return end
  local ok,M=pcall(require,'PRPGE_MailClient');if ok and M.Ask then M.Ask('Announce',{s=s,b=b});self.status=T('AdminMailSent','Sent to every survivor.')
   self.fields.mailS:setText('');self.fields.mailB:setText('') end
 end,'blue','Mail')
 local hr={x=mr.x,y=mr.y+mr.h+12,w=mr.w,h=r.y+r.h-mr.y-mr.h-12};local hy=self:card(hr,T('DangerHorde','HORDE'),'Horde',RED)
 local hw=math.floor((hr.w-40)/2)
 self:key({x=hr.x+14,y=hy,w=hw,h=44},T('AdminStart','Start'),function() admin('StartHorde',{}) end,'red','Horde')
 self:key({x=hr.x+26+hw,y=hy,w=hw,h=44},T('AdminEnd','End'),function() admin('EndHorde',{}) end,nil,'Horde')
 self:text(T('AdminHordeHint','The horde starts on the survivor picked in Players.'),hr.x+14,hy+54,Skin.MUTED,UIFont.Small,hr.w-28)
end
-- A-LIFE (only while Project A-Life is active): a test contract for the survivor picked in Players, from the start
-- 1.0.12 (user): DROP EVENTS - EVIL BLOOD (red), EVIL SOULS (blue), MONEY (green), each with its value, its time, START
-- and END; and the EVENT TICKETS: how rare they are, how they share that chance, how long and how strong a ticket is
local function dropsMod() local ok,D=pcall(require,'PRPGE_DropEventsClient');return ok and type(D)=='table' and D or nil end
function A:dropCard(c,kind,col,style,icon,title,info,values,unit)
 local B=boost();local D=dropsMod();local on=D and D.On(kind)
 local y=self:card(c,title,icon,col)
 local pulse=.6+.4*math.sin(now()*3)
 Skin.Rounded(self,c.x+14,y,c.w-28,76,8,on and {col[1]*.22*pulse,col[2]*.22*pulse,col[3]*.22*pulse} or {.03,.06,.045},1)
 self:drawRectBorder(c.x+14,y,c.w-28,76,on and 1 or .3,col[1],col[2],col[3])
 if on then
  local s=D.drops[kind];local v=kind=='money' and ('x'..B.FmtMult(s.v)) or (B.FmtMult(s.v)..'%')
  self:ctext(v..'   '..B.Clock(D.Left(kind)),c.x+c.w/2,y+8,col,UIFont.Large,c.w-40)
  self:ctext(info,c.x+c.w/2,y+52,Skin.TEXT,UIFont.Small,c.w-40)
 else self:ctext(T('AdminDropNoneRun','Not running.'),c.x+c.w/2,y+26,Skin.MUTED,UIFont.Medium,c.w-40) end
 y=y+88
 local vk='drop_'..kind..'_v';local tk='drop_'..kind..'_t'
 self[vk]=self[vk] or values[2];self[tk]=self[tk] or 30
 local x=c.x+14
 for _,v in ipairs(values) do local lab=unit=='x' and ('x'..(B and B.FmtMult(v) or v)) or (v..'%');x=x+self:chip(x,y,lab,self[vk]==v and col or Skin.MUTED,function() self[vk]=v end,vk..v)+6 end
 y=y+34;x=c.x+14
 for _,m in ipairs({15,30,60,120,360}) do x=x+self:chip(x,y,B and B.Duration(m) or tostring(m),self[tk]==m and col or Skin.MUTED,function() self[tk]=m end,tk..m)+6 end
 y=y+40
 local bw=math.floor((c.w-40)/2)
 self:key({x=c.x+14,y=y,w=bw,h=42},T('AdminDropStart','Start'),function() admin('DropEvent',{kind=kind,v=self[vk],minutes=self[tk]}) end,style,icon,nil,'dropgo'..kind)
 self:key({x=c.x+26+bw,y=y,w=bw,h=42},T('AdminDropEnd','End it now'),function() admin('DropEventEnd',{kind=kind}) end,on and 'red' or nil,'Timer',nil,'dropend'..kind)
 y=y+52
 local nl=math.min(3,math.floor((c.y+c.h-4-y)/(lh()+2)))   -- 1.0.12: only the lines the card has room for (under the Events tabs)
 if nl>=1 then local hint=T('AdminDrop_'..kind..'_Hint','');self:wrap(hint,c.x+14,y,c.w-28,Skin.MUTED,UIFont.Small,nl)
  if hint~='' then self:hit({x=c.x+8,y=y,w=c.w-16,h=c.y+c.h-y-2},function() end,'droptip'..kind,hint) end end   -- the whole text on hover
end
A.DRAW.drops=function(self,r)
 -- 1.0.12: three on top (Evil Blood, Evil Souls, Money), the clothing forge's two under them; the tickets have their own section
 local gap=12;local third=math.floor((r.w-2*gap)/3);local half=math.floor((r.w-gap)/2);local hh=math.floor((r.h-gap)/2)
 self:dropCard({x=r.x,y=r.y,w=third,h=hh},'blood',RED,'red','Item_PRPGE_EvilBlood',T('AdminDropBlood','EVIL BLOOD EVENT'),T('AdminDropBloodOn','Every kill can leave Evil Blood in the body.'),{10,25,50,100},'%')
 self:dropCard({x=r.x+third+gap,y=r.y,w=third,h=hh},'soul',BLUE,'blue','Item_PRPGE_EvilSoul',T('AdminDropSoul','EVIL SOULS EVENT'),T('AdminDropSoulOn','Every kill can leave Evil Souls in the body.'),{10,25,50,100},'%')
 self:dropCard({x=r.x+2*(third+gap),y=r.y,w=r.w-2*(third+gap),h=hh},'money',GREEN,'on','Coin',T('AdminDropMoney','MONEY EVENT'),T('AdminDropMoneyOn','Every body carries more money.'),{1.5,2,3,5},'x')
 self:dropCard({x=r.x,y=r.y+hh+gap,w=half,h=r.h-hh-gap},'marrow',{1,.84,.25},'on','Item_PRPGE_EvilMarrow',T('AdminDropMarrow','EVIL MARROW EVENT'),T('AdminDropMarrowOn','Every kill can leave Evil Marrow in the body.'),{10,25,50,100},'%')
 self:dropCard({x=r.x+half+gap,y=r.y+hh+gap,w=r.w-half-gap,h=r.h-hh-gap},'bile',{.50,.95,.35},'on','Item_PRPGE_EvilBile',T('AdminDropBile','EVIL BILE EVENT'),T('AdminDropBileOn','Every kill can leave Evil Bile in the body.'),{10,25,50,100},'%')
end
-- 1.0.12: the EVENT TICKETS in their own section (seven tickets: their settings did not fit beside the events)
A.DRAW.tickets=function(self,r)
 local c={x=r.x,y=r.y,w=r.w,h=r.h}
 local y=self:card(c,T('AdminTickets','EVENT TICKETS'),'Item_PRPGE_TicketXP',GOLD)
 local cw=math.floor((c.w-36)/2)
 local cols={{'TicketDropPercent','TicketMinutes','TicketWeightXPEvent','TicketWeightBox','TicketWeightBlood','TicketWeightSoul','TicketWeightMarrow','TicketWeightBile','TicketWeightMoney'},
  {'TicketXPMult','TicketBoxChance','TicketBloodChance','TicketSoulChance','TicketMarrowChance','TicketBileChance','TicketMoneyMult'}}
 local rowH=math.max(34,math.min(46,math.floor((c.y+c.h-y-16)/9)))
 for ci,keys in ipairs(cols) do
  local x=c.x+12+(ci-1)*(cw+12);local yy=y
  for _,k in ipairs(keys) do
   local d=S.BY_KEY[k]
   if d and yy+rowH<=c.y+c.h-4 then
    self:text(cfg(k),x+4,yy+(rowH-lh())/2,Skin.TEXT,UIFont.Small,cw*.62-8)
    local pre=(k:find('Mult$') and 'x') or ''
    self:bankStep(k,{x=x+cw*.62,y=yy+3,w=cw*.38,h=rowH-6},pre);yy=yy+rowH
   end
  end
  if ci==2 and yy+lh()*2<c.y+c.h-4 then self:wrap(T('AdminTicketsHint','A ticket starts its event for everyone; one used while it runs adds its minutes. The drop chance is for all tickets together, shared by their weights (0 = never).'),x+4,yy+10,cw-8,Skin.MUTED,UIFont.Small,4) end
 end
end
-- 1.0.12 (user: "all the events in the same place in the admin config: exp, boxes, blood, etc."): ONE Events section -
-- what runs now (each event with its value and time left, END ALL), then three tabs: XP, BOXES & MAIL / MATERIAL & MONEY
-- DROPS / EVENT TICKETS
A.EV_TABS={{'xp','AdminEvTabXP','XP, BOXES & MAIL','XP'},{'drops','AdminEvTabDrops','MATERIAL & MONEY DROPS','Coin'},{'tickets','AdminEvTabTickets','EVENT TICKETS','CZStar'}}
A.EV_DROPS={{'blood','AdminDropBlood','EVIL BLOOD EVENT',RED,'Item_PRPGE_EvilBlood'},{'soul','AdminDropSoul','EVIL SOULS EVENT',BLUE,'Item_PRPGE_EvilSoul'},
 {'marrow','AdminDropMarrow','EVIL MARROW EVENT',{1,.84,.25},'Item_PRPGE_EvilMarrow'},{'bile','AdminDropBile','EVIL BILE EVENT',{.50,.95,.35},'Item_PRPGE_EvilBile'},
 {'money','AdminDropMoney','MONEY EVENT',GREEN,'Coin'}}
-- the events running now: {name, value, time left, colour, icon, end}
function A.Running()
 local B=boost();local D=dropsMod();local out={}
 if B and safe(function() return B.Active() end,false) then out[#out+1]={T('AdminSecXP','XP event'),'x'..B.FmtMult(B.state.mult),B.Clock(B.Remaining()),GOLD,'XP',function() admin('XPBoostEnd',{}) end} end
 if B and safe(function() return B.HuntActive() end,false) then out[#out+1]={T('AdminHunt','Mystery Box hunt'),B.FmtMult(B.hunt.chance)..'%',B.Clock(B.HuntRemaining()),BLUE,'Parcel',function() admin('BoxHuntEnd',{}) end} end
 for _,e in ipairs(A.EV_DROPS) do
  local k=e[1]
  if D and B and safe(function() return D.On(k) end,false) then
   local s=D.drops[k] or {};local v=k=='money' and ('x'..B.FmtMult(tonumber(s.v) or 1)) or (B.FmtMult(tonumber(s.v) or 0)..'%')
   out[#out+1]={T(e[2],e[3]),v,B.Clock(D.Left(k)),e[4],e[5],function() admin('DropEventEnd',{kind=k}) end}
  end
 end
 return out
end
function A.EndAll() local n=0;for _,e in ipairs(A.Running()) do e[6]();n=n+1 end;return n end
A.DRAW.events=function(self,r)
 self.evTab=self.evTab or 'xp'
 local run=A.Running();local sh=60
 local sr={x=r.x,y=r.y,w=r.w,h=sh};local on=#run>0
 Skin.Rounded(self,sr.x,sr.y,sr.w,sr.h,8,on and {.10,.08,.02} or {.03,.06,.045},1)
 self:drawRectBorder(sr.x,sr.y,sr.w,sr.h,on and .9 or .35,GOLD[1],GOLD[2],GOLD[3])
 self:icon('Timer',sr.x+12,sr.y+(sh-30)/2,30,on and GOLD or Skin.MUTED)
 local lw=math.min(190,math.floor(sr.w*.16))
 self:text(T('AdminEvNow','RUNNING NOW'),sr.x+50,sr.y+10,GOLD,UIFont.Small,lw)
 self:text(on and tostring(#run) or T('AdminEvNone','No event running.'),sr.x+50,sr.y+12+lh(),on and Skin.IVORY or Skin.MUTED,on and UIFont.Medium or UIFont.Small,lw)
 local ew=math.min(190,math.floor(sr.w*.15));local x0=sr.x+60+lw;local room=sr.x+sr.w-ew-20-x0
 local cw=#run>0 and math.min(210,math.floor((room-(#run-1)*6)/#run)) or 0
 for i,e in ipairs(run) do
  local cr={x=x0+(i-1)*(cw+6),y=sr.y+8,w=cw,h=sh-16}
  local over=self:hit(cr,function() e[6]() end,'evrun'..i,e[1]..': '..T('AdminDropEnd','End it now'))
  Skin.Rounded(self,cr.x,cr.y,cr.w,cr.h,6,over and {.20,.06,.05} or {e[4][1]*.16,e[4][2]*.16,e[4][3]*.16},1)
  self:drawRectBorder(cr.x,cr.y,cr.w,cr.h,.85,e[4][1],e[4][2],e[4][3])
  local is=math.min(30,cr.h-12);self:icon(e[5],cr.x+6,cr.y+(cr.h-is)/2,is,e[4])
  self:text(e[1],cr.x+is+12,cr.y+4,e[4],UIFont.Small,cr.w-is-16)
  self:text(e[2]..'   '..e[3],cr.x+is+12,cr.y+cr.h-lh()-4,Skin.TEXT,UIFont.Small,cr.w-is-16)
 end
 self:key({x=sr.x+sr.w-ew-10,y=sr.y+10,w=ew,h=sh-20},T('AdminEvEndAll','END ALL'),function()
  if A.EndAll()==0 then self.status=T('AdminEvNone','No event running.') end end,on and 'red' or nil,'Timer',nil,'evEndAll')
 local ty=r.y+sh+10;local n=#A.EV_TABS;local tw=math.floor((r.w-(n-1)*8)/n)
 for i,t in ipairs(A.EV_TABS) do
  self:key({x=r.x+(i-1)*(tw+8),y=ty,w=tw,h=38},T(t[2],t[3]),function() self.evTab=t[1] end,self.evTab==t[1] and 'gold' or nil,t[4],nil,'evt'..t[1])
 end
 local br={x=r.x,y=ty+48,w=r.w,h=r.y+r.h-(ty+48)}
 if self.evTab=='drops' then A.DRAW.drops(self,br) elseif self.evTab=='tickets' then A.DRAW.tickets(self,br) else A.DRAW.events_xp(self,br) end
end
A.DRAW.alife=function(self,r)
 local half=math.floor((r.w-12)/2)
 local cr={x=r.x,y=r.y,w=half,h=r.h};local y=self:card(cr,T('ALJT_card','TEST CONTRACT'),'Survived',GOLD)
 y=y+self:wrap(T('ALJT_hint','Sends an A-Life contract invitation right now to the survivor picked in Players. Everything after that is the real thing: the mail, the meeting, the talk, the job and the report.'),cr.x+14,y,cr.w-28,Skin.MUTED,UIFont.Small,4)+10
 self.ajKind=self.ajKind or 'any';if self.ajNear==nil then self.ajNear=true end
 local kinds={{'any','ALJT_k_any','Any','Pin'},{'supply','ALJT_k_supply','Supplies','Parcel'},{'resupply','ALJT_k_resupply','Delivery','Trader'},
  {'bounty','ALJT_k_bounty','Bounty','Kills'},{'clear','ALJT_k_clear','Clear a camp','Danger'},{'escort','ALJT_k_escort','Bring home','Heart'},{'courier','ALJT_k_courier','Word','Mail'},{'patrol','ALJT_k_patrol','Patrol','Walk'}}
 local cols=4;local tw=math.floor((cr.w-28-(cols-1)*8)/cols);local th=math.max(70,lh()*2+52)
 for i,k in ipairs(kinds) do
  local row=math.floor((i-1)/cols);local col=(i-1)-row*cols
  local kr={x=cr.x+14+col*(tw+8),y=y+row*(th+8),w=tw,h=th}
  local id=k[1];self:tile(kr,T(k[2],k[3]),k[4],function() self.ajKind=id end,self.ajKind==id and 'gold' or nil,nil,'aj'..id)
 end
 y=y+2*(th+8)+6
 self:switch({x=cr.x+10,y=y,w=cr.w-20,h=36},T('ALJT_near','The nearest friendly A-Life person writes'),self.ajNear==true,function() self.ajNear=not self.ajNear end,'Radar','ALJT_near');y=y+46
 local bw=math.floor((cr.w-40)/2)
 self:key({x=cr.x+14,y=y,w=bw,h=46},T('ALJT_send','Send the invitation'),function() self.status=T('ALJT_sending','Invitation sent: check the PDA mail.');admin('ALifeJob',{kind=self.ajKind,near=self.ajNear==true}) end,'gold','Mail')
 self:key({x=cr.x+26+bw,y=y,w=bw,h=46},T('ALJT_clear','Clear the contracts'),function() admin('ALifeJobClear',{}) end,'red','Reset')
 -- how to test it, step by step, and your own contracts as they stand
 local sr={x=r.x+half+12,y=r.y,w=r.w-half-12,h=math.floor(r.h*.52)};local sy=self:card(sr,T('ALJT_how','HOW TO TEST'),'Contract',BLUE)
 local function fill(t) for _,f in ipairs({{'[MEET]','ALJC_meet'},{'[ACCEPT]','ALJC_accept'},{'[DONE]','ALJC_done'},{'[HANDIN]','ALJC_handin'}}) do
   local a,b=string.find(t,f[1],1,true);if a then t=string.sub(t,1,a-1)..'"'..T(f[2],'')..'"'..string.sub(t,b+1) end end;return t end
 for i=1,6 do local h=self:wrap(tostring(i)..'.  '..fill(T('ALJT_step'..i,'')),sr.x+14,sy,sr.w-28,Skin.TEXT,UIFont.Small,3);sy=sy+h+6;if sy>sr.y+sr.h-lh() then break end end
 local lr={x=sr.x,y=sr.y+sr.h+12,w=sr.w,h=r.y+r.h-sr.y-sr.h-12};local ly=self:card(lr,T('ALJT_mine','YOUR CONTRACTS'),'Survived',GREEN)
 local JC=PRPGE_ALifeJobsClient;local V=PRPGE_PDAContracts;local jobs=JC and JC.state and JC.state.jobs or {}
 if #jobs==0 then self:text(T('ALJT_none','None yet.'),lr.x+14,ly,Skin.MUTED,UIFont.Small,lr.w-28) end
 for _,j in ipairs(jobs) do
  if ly+lh()>lr.y+lr.h-8 then break end
  local t=V and V.Title and V.Title(j) or tostring(j.kind);local st=V and V.State and V.State(j) or tostring(j.st)
  self:text(t,lr.x+14,ly,Skin.TEXT,UIFont.Small,lr.w*.62);self:text(st,lr.x+lr.w*.66,ly,GOLD,UIFont.Small,lr.w*.32);ly=ly+lh()+6
 end
end
A.DRAW.world=function(self,r)
 local st=A.Status();local forced=st.forced or 0
 local sr={x=r.x,y=r.y,w=r.w,h=166};local y=self:card(sr,T('AdminStage','World danger'),'Danger',st.stage and STAGE_COL[clamp(st.stage,1,5)] or nil)
 local tw=math.floor((sr.w-24-5*10)/6)
 self:tile({x=sr.x+12,y=y,w=tw,h=sr.y+sr.h-y-12},T('AdminAuto','Auto'),'Calendar',function() admin('ForceStage',{stage=0}) end,forced==0 and 'blue' or nil,st.left and string.format(T('AdminNextIn','next in %s days'),st.left) or nil,'st0')
 for s=1,5 do
  local col=STAGE_COL[s];local cur=st.stage==s
  local rr={x=sr.x+12+s*(tw+10),y=y,w=tw,h=sr.y+sr.h-y-12}
  local over=self:hit(rr,function() admin('ForceStage',{stage=s}) end,'st'..s)
  Skin.Rounded(self,rr.x,rr.y,rr.w,rr.h,8,{col[1]*(cur and .30 or .10),col[2]*(cur and .30 or .10),col[3]*(cur and .30 or .10)},1)
  self:drawRectBorder(rr.x,rr.y,rr.w,rr.h,(over or cur) and 1 or .5,col[1],col[2],col[3])
  self:ctext(tostring(s),rr.x+rr.w/2,rr.y+8,col,UIFont.Large,rr.w)
  self:ctext(forced==s and T('AdminFixed','fixed by an admin') or (cur and T('AdminNow','now') or ''),rr.x+rr.w/2,rr.y+rr.h-24,col,UIFont.Small,rr.w-8)
 end
 y=sr.y+sr.h+12
 local dr={x=r.x,y=y,w=r.w,h=86};local dy=self:card(dr,cfg('WorldDangerDifficulty'),'Radar')
 local names={'DangerEasy','DangerNormal','DangerHard','DangerVeryHard','DangerInsane','DangerCustom'}
 local cur=math.floor(tonumber(self.draft.WorldDangerDifficulty) or 2);local cw=math.floor((dr.w-24-5*8)/6)
 for i,k in ipairs(names) do self:key({x=dr.x+12+(i-1)*(cw+8),y=dy,w=cw,h=34},T(k,k),function() self:set('WorldDangerDifficulty',i) end,cur==i and (i>=5 and 'red' or 'on') or nil) end
 y=dr.y+dr.h+12
 local half=math.floor((r.w-12)/2)
 local zr={x=r.x,y=y,w=half,h=r.y+r.h-y};local zy=self:card(zr,T('AdminZombieRules','Zombie rules'),'ZHealth')
 for _,k in ipairs({'DangerZombieRules','DangerZombieRespawn','DangerZombieInfection','DangerZombieSenses','DangerZombieSpeed'}) do
  local d=S.BY_KEY[k];if d then self:switch({x=zr.x+10,y=zy,w=zr.w-20,h=36},cfg(k),self.draft[k]~=false,function() self:set(k,self.draft[k]==false) end,k=='DangerZombieSpeed' and 'Run' or (k=='DangerZombieInfection' and 'Sickness' or (k=='DangerZombieRespawn' and 'Reset' or 'ZHealth')),k);zy=zy+40 end
 end
 local nr={x=r.x+half+12,y=y,w=r.w-half-12,h=r.y+r.h-y};local ny=self:card(nr,T('AdminNumbers','Stages and hordes'),'Horde')
 local defs={}
 for _,d in ipairs(self:defsFor({'Danger','Hordes'})) do if type(d.default)~='boolean' and d.key~='WorldDangerDifficulty' and d.key~='WorldDangerForcedStage' then defs[#defs+1]=d end end
 self:list('worldnums',{x=nr.x+10,y=ny,w=nr.w-14,h=nr.y+nr.h-ny-8},#defs,38,function(i,rr) self:settingRow(defs[i],rr) end)
end
-- Mystery Boxes: the catalog (SP local, MP through the box editor's own commands and replies)
local function boxes() local ok,B=pcall(require,'RPG_Client_BoxAdminUI');if ok and type(B)=='table' then return B end end
function A:boxRequest(command,args)
 local p=self.player
 if single() then
  local Cat=require 'RPG_Shared_BoxCatalog'
  if command=='BoxAdminDelete' then local ok,err=Cat.delete(args.id,args.revision);if not ok then self.status='ERROR: '..tostring(err);return false end;self.status=T('AdminSaved','Saved.') end   -- 1.0.9
  if command=='BoxAdminSave' then local ok,err=Cat.save(args.box,args.revision);if not ok then self.status='ERROR: '..tostring(err);return false end;self.status=T('AdminSaved','Saved.') end
  local B=boxes();if B then B.catalog=Cat.list();B.revision=Cat.revision();B.catalogReady=true end
  return true
 elseif sendClientCommand then sendClientCommand(p,'RPGSkillTree',command,args or {});return true end
end
local function deep(t) if type(t)~='table' then return t end;local o={};for k,v in pairs(t) do o[k]=deep(v) end;return o end
function A:boxDraft()
 local B=boxes();local cat=B and B.catalog or {}
 if (#cat==0) and single() then self:boxRequest('BoxAdminList',{});cat=B and B.catalog or {} end
 self.boxSel=clamp(self.boxSel or 1,1,math.max(1,#cat))
 local box=cat[self.boxSel];if not box then return nil,cat end
 local d=self.boxEdit
 if not d or d.id~=box.id or d.rev~=(B and B.revision) then d={id=box.id,rev=B and B.revision,box=deep(box),dirty=false};self.boxEdit=d end
 return d,cat
end
local function total(rw) local t=0;for _,e in ipairs(rw) do t=t+(tonumber(e.chance) or 0) end;return t end
-- 1.0.9: the chances back to 100 % keeping their proportions (the first one takes the rounding)
local function balance(rw)
 local t=total(rw);if t<=0 then return end;local acc=0
 for _,e in ipairs(rw) do e.chance=math.max(.01,math.floor((tonumber(e.chance) or 0)*100/t*100+.5)/100);acc=acc+e.chance end
 if rw[1] then rw[1].chance=math.floor((rw[1].chance+100-acc)*100+.5)/100 end
end
-- 1.0.9: saving a box (the Save key, or by itself): the console's copy shows the saved box at once; a save in
-- flight waits for the server's answer before the next one
function A:boxSave(d,sig)
 local Bx=boxes()
 local sent=self:boxRequest('BoxAdminSave',{box=deep(d.box),revision=d.rev})
 if sent==false then d.failSig=sig or d.sig;return false end
 if Bx and type(Bx.catalog)=='table' and not single() then for i,b in ipairs(Bx.catalog) do if b.id==d.id then Bx.catalog[i]=deep(d.box) end end end
 self.boxSaving={at=now(),rev=d.rev}
 self.boxEdit=nil;if d.id==self.boxNewId then self.boxNewId=nil end
 return true
end
A.DRAW.boxes=function(self,r)
 local d,cat=self:boxDraft()
 local lw=230;local lr={x=r.x,y=r.y,w=lw,h=r.h};local ly=self:card(lr,T('AdminSecBoxes','Mystery Boxes'),'Parcel',BLUE)
 self:wrap(T('AdminBoxChance','Kill drop chance with the Mystery Box node: 3 / 3.5 / 4 % by rank (find bonuses on top).'),lr.x+12,lr.y+lr.h-92,lw-24,Skin.MUTED,UIFont.Small,4)
 self:list('boxlist',{x=lr.x+10,y=ly,w=lr.w-14,h=lr.y+lr.h-ly-190},#cat,52,function(i,rr)   -- 1.0.9: room for New / Delete (1.0.10: and Load saved boxes)
  local b=cat[i];local sel=i==self.boxSel
  local over=self:hit(rr,function() self.boxSel=i;self.boxEdit=nil end,'bx'..i)
  Skin.Rounded(self,rr.x,rr.y,rr.w,rr.h,6,sel and {.06,.14,.24} or (over and {.04,.09,.14} or {.025,.05,.07}),1)
  self:drawRectBorder(rr.x,rr.y,rr.w,rr.h,sel and .9 or .3,BLUE[1],BLUE[2],BLUE[3])
  self:icon('Parcel',rr.x+8,rr.y+10,30,sel and GOLD or BLUE)
  self:text(tostring(b.name or b.id),rr.x+46,rr.y+6,sel and Skin.IVORY or Skin.TEXT,UIFont.Small,rr.w-54)
  local tag=(b.kills==false and b.hunt==false) and ('  '..T('AdminBoxTagOff','no drops')) or ((b.kills~=false and ('  '..T('AdminBoxTagKills','kills')) or '')..(b.hunt~=false and ('  '..T('AdminBoxTagHunt','hunt')) or ''))   -- 1.0.9
  local unsaved=b.id==self.boxNewId or (self.boxEdit and self.boxEdit.id==b.id and self.boxEdit.dirty)   -- 1.0.9
  if unsaved then self:text(T('AdminBoxUnsaved','NOT SAVED'),rr.x+46,rr.y+26,RED,UIFont.Small,rr.w-54)
  else self:text(#(b.rewards or {})..' '..T('AdminRewards','rewards')..tag,rr.x+46,rr.y+26,Skin.MUTED,UIFont.Small,rr.w-54) end
 end)
 -- 1.0.9: a new box (a draft until it is applied with its rewards) and deleting one (a second click within 3 s)
 do local kw=math.floor((lw-34)/2);local ky=lr.y+lr.h-140
  self:key({x=lr.x+10,y=ky,w=kw,h=36},T('AdminBoxNew','+ New box'),function()
   local Bx=boxes();if not Bx then return end;Bx.catalog=Bx.catalog or {}
   local id='box'..tostring(math.floor(now()*1000)%100000000)
   table.insert(Bx.catalog,{id=id,name=T('AdminBoxNewName','New box')..' '..(#Bx.catalog+1),drop=0,rewards={},kills=true,hunt=true})
   self.boxSel=#Bx.catalog;self.boxEdit=nil;self.boxNewId=id end,'gold','Parcel')
  local cur=cat[self.boxSel];local can=cur~=nil and cur.id~='default'
  local armed=can and self.boxDel and self.boxDel.id==cur.id and now()-self.boxDel.at<3
  self:key({x=lr.x+20+kw,y=ky,w=kw,h=36},armed and T('AdminBoxDeleteSure','Delete?') or T('AdminBoxDelete','Delete'),function()
   if not can then return end
   if not armed then self.boxDel={id=cur.id,at=now()};return end
   self.boxDel=nil;local Bx=boxes()
   if cur.id==self.boxNewId then for i,b in ipairs(Bx and Bx.catalog or {}) do if b.id==cur.id then table.remove(Bx.catalog,i);break end end;self.boxNewId=nil
   else self:boxRequest('BoxAdminDelete',{id=cur.id,revision=Bx and Bx.revision}) end
   self.boxEdit=nil;self.boxSel=1 end,can and 'red' or nil,'Reset')
  -- 1.0.10 (player report: the boxes were gone in a new save): every box change is also written to a file; load it
  -- here (a second click within 3 s replaces this world's boxes)
  local sure=self.boxFile and now()-self.boxFile<3
  self:key({x=lr.x+10,y=ky-44,w=lw-24,h=36},sure and T('AdminBoxFileSure','Replace the boxes?') or T('AdminBoxFileLoad','Load saved boxes'),function()
   if not sure then self.boxFile=now();return end
   self.boxFile=nil;self.boxEdit=nil;self.boxSel=1;self.boxNewId=nil
   if single() then local F=PRPGE_BoxFile;if F and F.Handle then F.Handle(self.player,'Import') end
   elseif sendClientCommand then sendClientCommand(self.player,'PRPGEBoxFile','Import',{}) end
  end,sure and 'gold' or nil,'Parcel',T('AdminBoxFileHint','Every box change is saved to Zomboid/Lua/SurvivorPDA_MysteryBoxes.txt on the computer running the world. In a new save, click here twice to bring the same boxes back.'))
 end
 local br={x=r.x+r.w-330,y=r.y,w=330,h=r.h}
 local mr={x=r.x+lw+12,y=r.y,w=br.x-r.x-lw-24,h=r.h}
 if not d then self:card(mr,T('AdminSecBoxes','Mystery Boxes'),'Parcel');return end
 local my=self:card(mr,tostring(d.box.name or d.box.id),'Parcel',GOLD)
 -- 1.0.9: the box's name (typed in place) and where it drops (saved with the box)
 self:text(T('AdminBoxName','Name'),mr.x+14,my+4,Skin.MUTED,UIFont.Small,90)
 local nf=self:field('boxName_'..tostring(d.id),mr.x+110,my,mr.w-124,26,d.box.name or '')
 local typed=nf and nf.getText and nf:getText()
 if typed and typed~='' and typed~=d.box.name and not typed:find('[\r\n]') and #typed<=96 then d.box.name=typed;d.dirty=true end
 my=my+34
 local sw=math.floor((mr.w-34)/2)
 self:switch({x=mr.x+10,y=my,w=sw,h=36},T('AdminBoxKills','Drops from kills'),d.box.kills~=false,function() d.box.kills=(d.box.kills==false);d.dirty=true end,'Kills')
 self:switch({x=mr.x+20+sw,y=my,w=sw,h=36},T('AdminBoxHunt','In the Box Hunt'),d.box.hunt~=false,function() d.box.hunt=(d.box.hunt==false);d.dirty=true end,'Parcel')
 my=my+44
 -- 1.0.9: the box's price at the SURVIVOR.NET BANK (Shift: steps of 500; Default = the setting's price)
 do local defP=math.floor(tonumber(S.Get('BankBoxPrice')) or 300);local cur=d.box.price==nil and defP or math.floor(tonumber(d.box.price) or 0)
  local label=d.box.price==nil and string.format(T('AdminBoxPriceDefault','Default (%s)'),'$'..defP) or (cur<=0 and T('AdminBoxNotSold','Not sold') or '$'..cur)
  local st=shift() and 500 or 50
  self:text(T('AdminBoxPrice','Bank price'),mr.x+14,my+8,Skin.MUTED,UIFont.Small,140)
  self:stepper({x=mr.x+160,y=my,w=230,h=32},label,function() d.box.price=math.max(0,cur-st);d.dirty=true end,function() d.box.price=math.min(10000000,cur+st);d.dirty=true end,GOLD,
   {get=function() return cur end,set=function(x) d.box.price=x;d.dirty=true end,min=0,max=10000000})
  self:key({x=mr.x+400,y=my,w=math.max(60,math.min(170,mr.w-414)),h=32},T('AdminBoxPriceReset','Default price'),function() d.box.price=nil;d.dirty=true end,nil,'Reset')
  my=my+42 end
 local rw=d.box.rewards or {};d.box.rewards=rw
 if d.id==self.boxNewId then d.dirty=true end   -- 1.0.9: a new box
 self:list('rewards',{x=mr.x+10,y=my,w=mr.w-14,h=mr.y+mr.h-my-96},#rw,46,function(i,rr)
  local e=rw[i];local tc=TIER_COL[e.tier or 'Normal'] or TIER_COL.Normal
  Skin.Rounded(self,rr.x,rr.y,rr.w,rr.h,6,{.025,.06,.045},1);self:drawRectBorder(rr.x,rr.y,rr.w,rr.h,.35,tc[1],tc[2],tc[3])
  self:itemIcon(e.type,rr.x+6,rr.y+4,rr.h-8)
  local nn=math.max(1,math.floor(tonumber(e.n) or 1))   -- 1.0.12: the amount of the reward (Zombie Blood x5)
  self:text(itemName(e.type)..(nn>1 and ('  x'..nn) or ''),rr.x+rr.h+4,rr.y+4,Skin.TEXT,UIFont.Small,rr.w-rr.h-430)
  self:text(e.type,rr.x+rr.h+4,rr.y+22,Skin.MUTED,UIFont.Small,rr.w-rr.h-430)
  self:stepper({x=rr.x+rr.w-412,y=rr.y+(rr.h-30)/2,w=104,h=30},'x'..nn,
   function() e.n=nn-1>1 and nn-1 or nil;d.dirty=true end,
   function() e.n=math.min(1000,nn+1);d.dirty=true end,tc,
   {get=function() return nn end,set=function(x) x=math.floor(tonumber(x) or 1);e.n=x>1 and math.min(1000,x) or nil;d.dirty=true end,min=1,max=1000})
  local tw=self:chip(rr.x+rr.w-300,rr.y+(rr.h-24)/2,T('AdminTier'..(e.tier or 'Normal'),e.tier or 'Normal'),tc,function()
   local k=1;for j,t in ipairs(TIERS) do if t==e.tier then k=j end end;e.tier=TIERS[PRPGE_Wrap(k+1,#TIERS)];d.dirty=true end,'tier'..i)
  local ch=tonumber(e.chance) or 0
  self:stepper({x=rr.x+rr.w-196,y=rr.y+(rr.h-30)/2,w=150,h=30},SP.Show(ch)..' %',
   function() e.chance=math.max(0,math.floor((ch-chanceStep())*100+.5)/100);d.dirty=true end,
   function() e.chance=math.min(100,math.floor((ch+chanceStep())*100+.5)/100);d.dirty=true end,tc,
   {get=function() return ch end,set=function(x) e.chance=x;d.dirty=true end,min=0,max=100,decimal=true})
  self:key({x=rr.x+rr.w-38,y=rr.y+(rr.h-30)/2,w=32,h=30},'X',function() local was=math.abs(total(rw)-100)<=.011;table.remove(rw,i);if was then balance(rw) end;d.dirty=true end,'red',nil,nil,'rm'..i)   -- 1.0.9: its share goes back
 end)
 local t=total(rw);local ok=math.abs(t-100)<=.011
 local fy=mr.y+mr.h-52
 self:chip(mr.x+14,fy-34,T('AdminTotal','TOTAL')..'  '..SP.Show(math.floor(t*100+.5)/100)..' % / 100 %',ok and GREEN or RED)
 self:text(T('AdminStepHint','Click: 0.5 %   Shift: 5 %   Alt: 0.1 %   Ctrl: 0.01 %'),mr.x+14,fy-56,Skin.MUTED,UIFont.Small,mr.w-28)
 if not ok then self:text(T('AdminTotalBad','The chances must add up to 100 %.'),mr.x+24+width(T('AdminTotal','TOTAL')..'  100.00 % / 100 %')+20,fy-30,RED,UIFont.Small,mr.w-260) end
 local bw=150
 self:key({x=mr.x+mr.w-3*bw-34,y=fy,w=bw,h=40},T('AdminBalance','Make it 100 %'),function()
  if t<=0 then return end;balance(rw);d.dirty=true end,nil,'Layout')
 self:key({x=mr.x+mr.w-2*bw-24,y=fy,w=bw,h=40},T('ConfigReload','Reload'),function() self.boxEdit=nil;self:boxRequest('BoxAdminList',{}) end,nil,'Reset')
 self:key({x=mr.x+mr.w-bw-14,y=fy,w=bw,h=40},T('ConfigSave','Save'),function()
  if not ok then self.status=T('AdminTotalBad','The chances must add up to 100 %.');return end
  self:boxSave(d) end,d.dirty and 'gold' or 'on','Pin')
 -- 1.0.9 (user: a custom box did not reach the bank): a box saves itself like every other control here, once its
 -- chances add up to 100 % and the clicks have stopped for a moment; until then the list marks it NOT SAVED
 do local parts={tostring(d.box.name),tostring(d.box.price),tostring(d.box.kills),tostring(d.box.hunt)}
  for _,e in ipairs(rw) do parts[#parts+1]=tostring(e.type)..'='..tostring(e.chance)..'='..tostring(e.tier)..'='..tostring(e.n) end
  local sig=table.concat(parts,'|');local tn=now()
  if sig~=d.sig then d.sig=sig;d.sigAt=tn end
  local Bx=boxes();local busy=self.boxSaving and tn-self.boxSaving.at<5 and (Bx and Bx.revision)==self.boxSaving.rev
  if d.dirty and ok and #rw>0 and not busy and d.failSig~=sig and tn-(d.sigAt or tn)>=.8 then self:boxSave(d,sig) end
 end
 self:browser('boxitems',br,function(full)
  for _,e in ipairs(rw) do if e.type==full then self.status=T('AdminAlready','Already in the list.');return end end
  -- 1.0.9: the first item takes 100 %; another takes its share and the total stays 100 % (proportions kept)
  local n=#rw;local t0=total(rw)
  if n==0 then rw[1]={type=full,chance=100,tier='Normal'}
  elseif math.abs(t0-100)>.011 then rw[n+1]={type=full,chance=1,tier='Normal'}
  else local share=math.floor(100/(n+1)*100+.5)/100;local acc=0
   for _,e in ipairs(rw) do e.chance=math.max(.01,math.floor((tonumber(e.chance) or 0)*(100-share)/100*100+.5)/100);acc=acc+e.chance end
   rw[n+1]={type=full,chance=math.floor((100-acc)*100+.5)/100,tier='Normal'} end
  d.dirty=true;self.scroll.rewards=#rw
 end,T('AdminAddItems','Add items'))
end
-- Traders: what each one sells and buys (the trader stock editor's commands and replies)
local function pool() local ok,U=pcall(require,'PRPGE_TraderPoolUI');if ok and type(U)=='table' then return U end end
local function copyE(e,kind) local c={item=e.item,price=e.price};if kind=='sells' then c.stock={e.stock[1],e.stock[2]};c.tier=e.tier or 1 else c.want={e.want[1],e.want[2]} end;return c end
function A:traderDraft()
 local U=pool();if not U then return nil,{} end
 if not U.state.data and not self.poolAsked then self.poolAsked=true;U.Request('Get',{}) end
 local list={};for _,t in ipairs(U.state.data and U.state.data.traders or {}) do if t.active then list[#list+1]=t end end
 self.trSel=clamp(self.trSel or 1,1,math.max(1,#list));local t=list[self.trSel];if not t then return nil,list end
 self.trDrafts=self.trDrafts or {}
 local d=self.trDrafts[t.id]
 if not d or d.rev~=t.rev then d={rev=t.rev,sells={},buys={},dirty=false};for i,e in ipairs(t.sells) do d.sells[i]=copyE(e,'sells') end;for i,e in ipairs(t.buys) do d.buys[i]=copyE(e,'buys') end;self.trDrafts[t.id]=d end
 return d,list,t
end
A.DRAW.traders=function(self,r)
 local d,list,t=self:traderDraft()
 local hr={x=r.x,y=r.y,w=r.w,h=56};Skin.Rounded(self,hr.x,hr.y,hr.w,hr.h,8,{.02,.05,.036},.96)
 local x=hr.x+10
 local tw=math.floor((r.w-20-(math.max(1,#list)-1)*6)/math.max(1,#list))
 for i,tr in ipairs(list) do self:key({x=x+(i-1)*(tw+6),y=hr.y+8,w=tw,h=40},tostring(tr.name),function() self.trSel=i end,i==self.trSel and 'gold' or nil,'Trader',nil,'tr'..i) end
 if not d then self:text(T('AdminLoading','Loading...'),r.x+14,r.y+80,Skin.MUTED);return end
 self.trKind=self.trKind or 'sells';local kind=self.trKind
 local br={x=r.x+r.w-330,y=r.y+68,w=330,h=r.h-68}
 local mr={x=r.x,y=r.y+68,w=br.x-r.x-12,h=r.h-68}
 local my=self:card(mr,nil)
 self:key({x=mr.x+12,y=my,w=180,h=36},T('TrPoolForSale','FOR SALE'),function() self.trKind='sells' end,kind=='sells' and 'on' or nil,'Trader')
 self:key({x=mr.x+198,y=my,w=180,h=36},T('TrPoolWanted','WANTED'),function() self.trKind='buys' end,kind=='buys' and 'blue' or nil,'Voucher')
 if t.custom then self:chip(mr.x+390,my+6,T('AdminCustomList','edited list'),GOLD) end
 my=my+46
 local rows=d[kind]
 self:text(T('AdminPrice','Price $'),mr.x+mr.w-470,my,Skin.MUTED);self:text(kind=='sells' and T('AdminStock','Stock min / max') or T('AdminWant','Wanted min / max'),mr.x+mr.w-300,my,Skin.MUTED)
 if kind=='sells' then self:text(T('AdminLevel','Level'),mr.x+mr.w-112,my,Skin.MUTED) end
 my=my+20
 self:list('trrows',{x=mr.x+10,y=my,w=mr.w-14,h=mr.y+mr.h-my-60},#rows,46,function(i,rr)
  local e=rows[i];local q=kind=='sells' and e.stock or e.want
  Skin.Rounded(self,rr.x,rr.y,rr.w,rr.h,6,{.025,.06,.045},1);self:drawRectBorder(rr.x,rr.y,rr.w,rr.h,.3,GREEN[1],GREEN[2],GREEN[3])
  self:itemIcon(e.item,rr.x+6,rr.y+4,rr.h-8)
  self:text(itemName(e.item),rr.x+rr.h+4,rr.y+(rr.h-lh())/2,Skin.TEXT,UIFont.Small,rr.w-rr.h-520)
  local function bump(f,k,lo,hi) return function() local v=f();v=clamp(v+k*(shift() and 10 or 1),lo,hi);return v end end
  self:stepper({x=rr.x+rr.w-480,y=rr.y+8,w=140,h=30},'$'..tostring(e.price),function() e.price=math.max(1,e.price-(shift() and 50 or 5));d.dirty=true end,function() e.price=math.min(100000,e.price+(shift() and 50 or 5));d.dirty=true end,GOLD,
   {get=function() return e.price end,set=function(x) e.price=x;d.dirty=true end,min=1,max=100000})
  self:stepper({x=rr.x+rr.w-330,y=rr.y+8,w=92,h=30},tostring(q[1]),function() q[1]=math.max(0,q[1]-1);d.dirty=true end,function() q[1]=math.min(q[2],q[1]+1);d.dirty=true end,nil,{get=function() return q[1] end,set=function(x) q[1]=math.min(q[2],x);d.dirty=true end,min=0,max=999})
  self:stepper({x=rr.x+rr.w-234,y=rr.y+8,w=92,h=30},tostring(q[2]),function() q[2]=math.max(math.max(1,q[1]),q[2]-1);d.dirty=true end,function() q[2]=math.min(999,q[2]+1);d.dirty=true end,nil,{get=function() return q[2] end,set=function(x) q[2]=math.max(math.max(1,q[1]),x);d.dirty=true end,min=1,max=999})
  if kind=='sells' then self:stepper({x=rr.x+rr.w-136,y=rr.y+8,w=92,h=30},tostring(e.tier),function() e.tier=math.max(1,e.tier-1);d.dirty=true end,function() e.tier=math.min(5,e.tier+1);d.dirty=true end,BLUE,{get=function() return e.tier end,set=function(x) e.tier=x;d.dirty=true end,min=1,max=5}) end
  self:key({x=rr.x+rr.w-38,y=rr.y+8,w=32,h=30},'X',function() if #rows>1 then table.remove(rows,i);d.dirty=true end end,'red',nil,nil,'trm'..i)
 end)
 local fy=mr.y+mr.h-52;local U=pool()
 if U and U.state.message then self:text(U.state.message,mr.x+14,fy+12,U.state.ok and GREEN or RED,UIFont.Small,mr.w-520) end
 local bw=150
 self:key({x=mr.x+mr.w-3*bw-34,y=fy,w=bw,h=40},T('AdminDefaults','Shipped list'),function() U.Request('Reset',{tr=t.id,rev=t.rev});self.trDrafts[t.id]=nil end,'red','Reset')
 self:key({x=mr.x+mr.w-2*bw-24,y=fy,w=bw,h=40},T('ConfigReload','Reload'),function() self.trDrafts={};U.Request('Get',{}) end,nil,'Reset')
 self:key({x=mr.x+mr.w-bw-14,y=fy,w=bw,h=40},T('ConfigSave','Save'),function() U.Request('Save',{tr=t.id,rev=t.rev,sells=d.sells,buys=d.buys}) end,d.dirty and 'gold' or 'on','Pin')
 self:browser('tritems',br,function(full)
  for _,e in ipairs(rows) do if e.item==full then self.status=T('AdminAlready','Already in the list.');return end end
  if #rows>=60 then return end
  if kind=='sells' then rows[#rows+1]={item=full,price=10,stock={1,3},tier=1} else rows[#rows+1]={item=full,price=10,want={1,5}} end
  d.dirty=true;self.scroll.trrows=#rows
 end,T('AdminAddItems','Add items'))
end
-- Survivor PDA 1.0.9: BANK - everything of the SURVIVOR.NET BANK in one place (settings, sent like the Settings page)
local BankData=nil
local function bankData() if BankData==nil then local ok,M=pcall(require,'PRPGE_BankData');BankData=ok and M or false end;return BankData or nil end
function A:bankStep(key,sr,prefix,col)
 local d=S.BY_KEY[key];if not d then return end
 local v=self.draft[key];local n=tonumber(v) or d.default
 local st=key:find('^BankPay') and 1 or stepOf(d)
 local function add(k) local x=clamp(n+k*st*(shift() and 10 or 1),d.min,d.max);if not d.decimal then x=math.floor(x+.5) else x=math.floor(x*100+.5)/100 end;self:set(key,x) end
 self:stepper(sr,(prefix or '')..SP.Show(n)..((key:find('Percent$') or key=='BankJackpotCut') and ' %' or ''),function() add(-1) end,function() add(1) end,col or GOLD,
  {get=function() return n end,set=function(x) self:set(key,x) end,min=d.min,max=d.max,decimal=d.decimal})
end
local rtpKey,rtpVal=nil,nil
function A:bankReturn()
 local BD=bankData();if not BD then return nil end
 local pt=BD.DefaultPaytable();local parts={}
 for k,key in pairs(BD.PAY_KEYS) do pt.three[k]=tonumber(self.draft[key]) or pt.three[k];parts[#parts+1]=tostring(pt.three[k]) end
 pt.cc=tonumber(self.draft.BankPayCC) or pt.cc;pt.dd=tonumber(self.draft.BankPayDD) or pt.dd;pt.d1=tonumber(self.draft.BankPayD1) or pt.d1
 local key=table.concat(parts,',')..'|'..pt.cc..'|'..pt.dd..'|'..pt.d1
 if key~=rtpKey then rtpKey=key;rtpVal=BD.Return(pt) end
 return rtpVal
end
-- 1.0.11: the SURVIVOR CASINO games: the wheel's price and cooldown, the blackjack bets (0 = that game closed)
A.DRAW.casino=function(self,r)
 local gap=12;local cw=math.floor((r.w-gap*3)/4)   -- 1.0.12: four cards (the forge, pachinko)
 local cards={{x=r.x+cw+gap,y=r.y,w=cw,h=r.h,t=T('AdminCasinoWheel','WHEEL OF FORTUNE'),k={{'BankWheelPrice','$'},{'BankWheelCooldown',''},{'BankWheelSkipPrice','$'}},hint=T('AdminCasinoWheelHint','The price of a spin (0 = the wheel is closed), the real minutes a survivor waits after a spin (60 = one hour, 0 = no wait) and the price to skip that wait (0 = no skip). Prizes and chances are on the wheel page.')},
  {x=r.x+2*(cw+gap),y=r.y,w=cw,h=r.h,t=T('AdminCasinoBJ','BLACKJACK'),k={{'BankBJMin','$'},{'BankBJMax','$'}},hint=T('AdminCasinoBJHint','The smallest and the biggest bet at the table (maximum 0 = the table is closed). Blackjack pays 6 to 5, the dealer hits soft 17.')}}
 local ph=math.floor((r.h-gap)*.40)   -- 1.0.12: pachinko and roulette share the fourth column
 cards[#cards+1]={x=r.x+3*(cw+gap),y=r.y+ph+gap,w=r.w-3*(cw+gap),h=r.h-ph-gap,t=T('AdminCasinoRoulette','ROULETTE'),k={{'BankRouletteMin','$'},{'BankRouletteMax','$'},{'BankRouletteMaxPlayers',''},{'BankRouletteBetSeconds',''}},hint=T('AdminCasinoRouletteHint','The smallest chip, the most one survivor bets in a round (0 = the tables are closed), the seats a room can have and the seconds to bet. European rules: it returns 97.3 percent.')}
 cards[#cards+1]={x=r.x+3*(cw+gap),y=r.y,w=r.w-3*(cw+gap),h=ph,t=T('AdminCasinoPachi','PACHINKO'),k={{'BankPachiMin','$'},{'BankPachiMax','$'}},hint=T('AdminCasinoPachiHint','The smallest and the biggest stake per ball (maximum 0 = the machine is closed). It returns about 88 percent, like the slot machine; every ball adds $1 to the jackpot.')}
 local _forge={x=r.x+2*(cw+gap),y=r.y,w=cw,h=r.h,t=T('AdminCasinoForge','FORGE'),k={{'BankForgePricePercent',''},{'BankForgeBloodPercent',''},{'BankMendPricePercent',''},{'BankMendSoulPercent',''}},sw={'BankForgeEnabled','BankForgeBreak'},hint=T('AdminCasinoForgeHint','What a try at the forge costs (100 = as listed) in money and in Zombie Blood, whether a failure from level V on can destroy the weapon, and the forge on or off.')}
 -- 1.0.12: every game card with its own switch and icon (wheel, blackjack, roulette, pachinko)
 local SWK={'BankWheelEnabled','BankBlackjackEnabled','BankRouletteEnabled','BankPachinkoEnabled'};local ICN={'CZWheel','CZCards','CZRoulette','CZPachinko'}
 for i,c in ipairs(cards) do c.sw={SWK[i]};c.icon=ICN[i] end
 self:slotCard({x=r.x,y=r.y,w=cw,h=r.h})   -- 1.0.12: the slot machine (from the bank section)
 for _,c in ipairs(cards) do
  local y=self:card(c,c.t,c.icon or 'Slots',GOLD)
  for _,k in ipairs(c.sw or {}) do if S.BY_KEY[k] then local key=k;local v=self.draft[key];self:switch({x=c.x+14,y=y,w=c.w-28,h=36},cfg(key),v==true,function() self:set(key,not (self.draft[key]==true)) end,FEATURE_ICON[key] or 'Gear',key);y=y+44 end end
  for _,e in ipairs(c.k) do
   if S.BY_KEY[e[1]] then
    self:text(cfg(e[1]),c.x+18,y+(40-lh())/2,Skin.TEXT,UIFont.Small,c.w*.5-24)
    self:bankStep(e[1],{x=c.x+c.w*.52,y=y+3,w=c.w*.48-12,h=34},e[2]);y=y+46
   end
  end
  y=y+6;self:wrap(c.hint,c.x+14,y,c.w-28,Skin.MUTED,UIFont.Small,5)
 end
end
-- 1.0.12 (user): the FORGE in its own section: BLOOD ENHANCEMENT and SOUL MENDING
A.DRAW.forge=function(self,r)
 local gap=12;local cw=math.floor((r.w-2*gap)/3)   -- 1.0.12: + the clothing forge
 self:switchCard({x=r.x,y=r.y,w=cw,h=r.h},T('FG_tab_enhance','BLOOD ENHANCEMENT'),'Forge',{'BankForgeEnabled','BankForgeBreak'},{{'BankForgePricePercent',''},{'BankForgeBloodPercent',''}},
  T('AdminForgeBloodHint','What a try at the forge costs (100 = as listed) in money and in Evil Blood, and whether a failure from level V on can destroy the weapon.'))
 self:switchCard({x=r.x+cw+gap,y=r.y,w=cw,h=r.h},T('FG_tab_mend','SOUL MENDING'),'Heart',{'BankSoulMendEnabled'},{{'BankMendPricePercent',''},{'BankMendSoulPercent',''}},
  T('AdminForgeMendHint','What a repair or a bonus reroll with Evil Souls costs (100 = as listed) in money and in souls.'))
 self:switchCard({x=r.x+2*(cw+gap),y=r.y,w=r.w-2*(cw+gap),h=r.h},T('AdminClothForge','CLOTHING FORGE'),'Forge',{'BankClothForgeEnabled'},
  {{'BankWeavePricePercent',''},{'BankWeaveMarrowPercent',''},{'BankStitchPricePercent',''},{'BankStitchBilePercent',''}},
  T('AdminClothForgeHint','MARROW WEAVING and BILE STITCHING: what a weave try, a repair or a bonus reroll costs (100 = as listed) in money and in Evil Marrow / Evil Bile.'))
end
A.DRAW.bank=function(self,r)
 local gap=12;local cw=math.floor((r.w-2*gap)/3)
 local c1={x=r.x,y=r.y,w=cw,h=r.h};local c2={x=r.x+cw+gap,y=r.y,w=cw,h=r.h};local c3={x=r.x+2*(cw+gap),y=r.y,w=r.w-2*(cw+gap),h=r.h}
 -- account and fees
 -- 1.0.10: the account card on top, the transfers card under it
 local h1=math.floor(r.h*.55);local c1t={x=c1.x,y=c1.y+h1+gap,w=c1.w,h=c1.h-h1-gap};c1={x=c1.x,y=c1.y,w=c1.w,h=h1}
 local c2t={x=c2.x,y=c2.y+h1+gap,w=c2.w,h=c2.h-h1-gap};c2={x=c2.x,y=c2.y,w=c2.w,h=h1}   -- 1.0.12: live trades under the box prices
 local y=self:card(c1,T('AdminBankAccount','ACCOUNT & FEES'),'Bank',GOLD)
 do local d=S.BY_KEY.BankEnabled;if d then self:settingRow(d,{x=c1.x+10,y=y,w=c1.w-20,h=40});y=y+46 end end
 for _,e in ipairs({{'BankAccountFee','$'},{'BankFeePercent',''},{'BankInterestPercent',''}}) do
  if S.BY_KEY[e[1]] then
   self:text(cfg(e[1]),c1.x+18,y+(40-lh())/2,Skin.TEXT,UIFont.Small,c1.w*.5-24)
   self:bankStep(e[1],{x=c1.x+c1.w*.52,y=y+3,w=c1.w*.48-12,h=34},e[2]);y=y+46
  end
 end
 y=y+6;self:wrap(T('AdminBankAccountHint','The fee is taken from every deposit, withdrawal and share trade. The interest is added to every account once per in-game day.'),c1.x+14,y,c1.w-28,Skin.MUTED,UIFont.Small,4)
 -- 1.0.10: transfers between survivors: on / off, the fee (a share, at least the minimum), the most per transfer (0 = no limit)
 y=self:card(c1t,T('AdminBankXfer','TRANSFERS'),'Transfer',GOLD)
 do local d=S.BY_KEY.BankTransferEnabled;if d then self:settingRow(d,{x=c1t.x+10,y=y,w=c1t.w-20,h=40});y=y+46 end end
 for _,e in ipairs({{'BankTransferFeePercent',''},{'BankTransferFeeMin','$'},{'BankTransferMax','$'}}) do
  if S.BY_KEY[e[1]] and y+40<=c1t.y+c1t.h-6 then
   self:text(cfg(e[1]),c1t.x+18,y+(40-lh())/2,Skin.TEXT,UIFont.Small,c1t.w*.5-24)
   self:bankStep(e[1],{x=c1t.x+c1t.w*.52,y=y+3,w=c1t.w*.48-12,h=34},e[2]);y=y+46
  end
 end
 if y+lh()<c1t.y+c1t.h-8 then self:wrap(T('AdminBankXferHint','Bank to bank between survivors online with an account. The sender pays the fee on top. Maximum 0 = no limit.'),c1t.x+14,y+4,c1t.w-28,Skin.MUTED,UIFont.Small,3) end
 -- Mystery Box prices
 y=self:card(c2,T('AdminBankBoxes','MYSTERY BOX PRICES'),'Parcel',GOLD)
 for _,e in ipairs({{'BankBoxNormal','RPGSkillTree.Randombox_Normal','BankBoxNameNormal','Mystery Box'},{'BankBoxRare','RPGSkillTree.Randombox_Rare','BankBoxNameRare','Rare Mystery Box'},
   {'BankBoxLegendary','RPGSkillTree.Randombox_Legendary','BankBoxNameLegendary','Legendary Mystery Box'},{'BankBoxPrice','RPGSkillTree.Randombox_Normal','AdminBankCustom','Custom boxes'}}) do
  local d=S.BY_KEY[e[1]]
  if d then
   self:itemIcon(e[2],c2.x+10,y+4,32);self:text(T(e[3],e[4]),c2.x+50,y+(40-lh())/2,Skin.TEXT,UIFont.Small,c2.w*.52-56)
   self:bankStep(e[1],{x=c2.x+c2.w*.52,y=y+3,w=c2.w*.48-12,h=34},'$');y=y+46
  end
 end
 y=y+6;self:wrap(T('AdminBankBoxesHint','A custom box can have its own price (Mystery Boxes > the box > Bank price); the last price here is for the custom boxes without one. 0 = not sold.'),c2.x+14,y,c2.w-28,Skin.MUTED,UIFont.Small,4)
 -- 1.0.12 (player report): the courier fee of live trades
 self:switchCard(c2t,T('AdminTradeFee','LIVE TRADES'),'Transfer',{},{{'TradeFreeTiles',''},{'TradeFeeBase','$'},{'TradeFeeKg','$'},{'TradeFeeMoneyPercent',''}},
  T('AdminTradeFeeHint','Free near each other. Farther away each side pays for what it sends: the fee + the fee a kg (x1 up to 300 tiles, x2 up to 1000, x3 beyond) and a share of the money.'))
 -- 1.0.12 (user): the slot machine is in CASINO; here the parts of the bank
 self:switchCard(c3,T('AdminBankParts','PARTS OF THE BANK'),'Bank',{'BankMarketEnabled','BankBoxShopEnabled','BankCasinoEnabled','BankForgeEnabled','BankPawnEnabled','BankPawnEveryDay'},{{'BankPawnPricePercent',''},{'BankPawnWeekCap','$'},{'BankPawnPlayerCap','$'},{'BankPawnListFee','$'},{'BankPawnListFeeKg','$'}},
  T('AdminBankPartsHint','A part switched off is gone from every PDA and its server work stops (the stock market no longer moves). Nothing is lost: it comes back as it was.'))
end
-- 1.0.12: a card of switches and steppers {key, prefix}, then its hint
function A:switchCard(c,title,icon,sw,k,hint)
 local y=self:card(c,title,icon,GOLD)
 for _,key in ipairs(sw or {}) do if S.BY_KEY[key] then local kk=key;self:switch({x=c.x+14,y=y,w=c.w-28,h=36},cfg(kk),self.draft[kk]==true,function() self:set(kk,not (self.draft[kk]==true)) end,FEATURE_ICON[kk] or 'Gear',kk);y=y+44 end end
 for _,e in ipairs(k or {}) do
  if S.BY_KEY[e[1]] then self:text(cfg(e[1]),c.x+18,y+(40-lh())/2,Skin.TEXT,UIFont.Small,c.w*.5-24);self:bankStep(e[1],{x=c.x+c.w*.52,y=y+3,w=c.w*.48-12,h=34},e[2]);y=y+46 end
 end
 if hint then y=y+6;self:wrap(hint,c.x+14,y,c.w-28,Skin.MUTED,UIFont.Small,6) end
 return y
end
-- 1.0.12: the slot machine card (CASINO): its switch, the biggest bet, the jackpot, the paytable and what it pays back
function A:slotCard(c3)
 local y=self:card(c3,T('AdminBankSlots','SLOT MACHINE'),'Slots',GOLD)
 do local kk='BankSlotsEnabled';if S.BY_KEY[kk] then self:switch({x=c3.x+14,y=y,w=c3.w-28,h=36},cfg(kk),self.draft[kk]==true,function() self:set(kk,not (self.draft[kk]==true)) end,FEATURE_ICON[kk] or 'Gear',kk);y=y+44 end end
 for _,k in ipairs({'BankSlotMaxBet','BankJackpotSeed','BankJackpotCut'}) do
  local d=S.BY_KEY[k]
  if d then self:text(cfg(k),c3.x+14,y+(34-lh())/2,Skin.TEXT,UIFont.Small,c3.w*.5-20);self:bankStep(k,{x=c3.x+c3.w*.52,y=y+2,w=c3.w*.48-12,h=30},k=='BankJackpotCut' and '' or '$');y=y+38 end
 end
 local BD=bankData()
 if BD then
  y=y+4;self:text(T('AdminBankPaytable','PAYTABLE (x the bet)'),c3.x+14,y,GOLD,UIFont.Small,c3.w-28);y=y+lh()+6
  local rows={}
  for _,k in ipairs(BD.ORDER) do rows[#rows+1]={key=BD.PAY_KEYS[k],syms={k,k,k}} end
  rows[#rows+1]={key='BankPayCC',syms={'C','C'},label=T('BankPayAny2','Two cherries')}
  rows[#rows+1]={key='BankPayDD',syms={'D','D'},label=T('BankPay2D','Two diamonds')}
  rows[#rows+1]={key='BankPayD1',syms={'D'},label=T('BankPay1D','One diamond')}
  local bottom=c3.y+c3.h-lh(UIFont.Medium)-28
  self:list('bankpay',{x=c3.x+10,y=y,w=c3.w-14,h=bottom-y},#rows,34,function(i,rr)
   local e=rows[i];local s=rr.h-6
   for j,k in ipairs(e.syms) do local sym=BD.SYMBOLS[k];if sym then self:itemIcon(sym.item,rr.x+4+(j-1)*(s+2),rr.y+3,s) end end
   if e.label then self:text(e.label,rr.x+8+3*(s+2),rr.y+(rr.h-lh())/2,Skin.MUTED,UIFont.Small,rr.w*.55-3*(s+2)-12) end
   self:bankStep(e.key,{x=rr.x+rr.w*.55,y=rr.y+2,w=rr.w*.45-10,h=rr.h-4},'x',e.key=='BankPayD' and GOLD or BLUE)
  end)
  -- what it pays back (the jackpot comes on top)
  local rtp=self:bankReturn()
  if rtp then
   local col=rtp>=1 and RED or (rtp>=.97 and AMBER or GREEN)
   local s=string.format(T('AdminBankReturn','Pays back: %s of the bets (+ the jackpot)'),string.format('%.1f%%',rtp*100))
   self:text(s,c3.x+14,c3.y+c3.h-lh(UIFont.Medium)-16,col,UIFont.Medium,c3.w-28)
   if rtp>=1 then self:text(T('AdminBankLoses','The bank loses money with this paytable'),c3.x+14,c3.y+c3.h-lh()-4,RED,UIFont.Small,c3.w-28) end
  end
 end
end
-- 1.0.12 (user): the settings layout's ten sections (two rows of keys with icons, the most important first); in each its
-- switch and main values, then MORE OPTIONS (the detailed tuning)
A.DRAW.settings=function(self,r)
 local LAY=require 'PRPGE_SettingsLayout';local groups=LAY.Ids();local per=math.ceil(#groups/2);local gw=math.floor((r.w-(per-1)*6)/per)
 if not LAY.BY_ID[self.group or ''] then self.group=groups[1] end
 for i,g in ipairs(groups) do local s=LAY.BY_ID[g];local row=math.floor((i-1)/per);local col=(i-1)-row*per
  self:key({x=r.x+col*(gw+6),y=r.y+row*42,w=gw,h=36},T(s.key,s.fb),function() self.group=g;self.scroll.settings=0 end,self.group==g and 'on' or nil,s.icon,nil,'g'..g) end
 local top=r.y+84;local cr={x=r.x,y=top,w=r.w,h=r.h-(top-r.y)};local y=self:card(cr,nil)
 local custom=math.floor(tonumber(self.draft.WorldDangerDifficulty) or 2)==6
 local rows=LAY.Rows(self.group,S.DEFS,function(d) return d.panel~=false and (custom or not d.custom) end)
 self:list('settings',{x=cr.x+10,y=y,w=cr.w-14,h=cr.y+cr.h-y-8},#rows,40,function(i,rr) local w=rows[i]
  if w.head then self:drawRect(rr.x+4,rr.y+rr.h/2,rr.w-8,1,.6,GOLD[1],GOLD[2],GOLD[3]);self:text(T('CfgMore','MORE OPTIONS'),rr.x+10,rr.y+(rr.h/2-lh())-2,GOLD,UIFont.Small,rr.w-20)
  else self:settingRow(w.d,rr) end end)
end
----------------------------------------------------------------------------
-- Window: header (live chips), the rail, the section, the footer line.
----------------------------------------------------------------------------
function A:go(sec) if sec=='drops' or sec=='tickets' then self.evTab=sec;sec='events' end;self.sec=sec end   -- 1.0.12: their tabs of Events
function A:prerender()
 -- closes only on the server's answer (a demoted admin), never while a fresh check is on its way
 if not single() and C.ready and C.admin~=true then A.Close();return end
 if (single() or C.ready) and not A.Allowed() then A.Close();return end   -- 1.0.12: also when a server takes the admin role
 self.mx,self.my=getMouseX()-self:getAbsoluteX(),getMouseY()-self:getAbsoluteY()
 self.hits={};self.wheel={};self.placed={}
 self:drawRect(0,0,self.width,self.height,.97,Skin.BG[1],Skin.BG[2],Skin.BG[3])
 Skin.Decor(self,0,0,self.width,self.height,Skin.EDGE,.45)
 -- header
 self:icon('Server',18,14,38,GOLD)
 self:text(T('AdminConsoleTitle','SURVIVOR PDA - ADMIN PANEL'),64,10,Skin.IVORY,UIFont.Large,self.width-520)
 self:text(T('AdminConsoleHint','Live control of the server: every change reaches all players.'),64,14+lh(UIFont.Large),Skin.MUTED,UIFont.Small,self.width-520)
 local st=A.Status();local B=boost();local cx=self.width-70
 local function hchip(label,c) local w=width(label)+20;cx=cx-w-8;self:chip(cx,22,label,c) end
 if B and B.Active() then hchip('XP x'..B.FmtMult(B.state.mult)..'  '..B.Clock(B.Remaining()),GOLD) end
 if B and B.HuntActive() then hchip(T('HuntTag','BOX HUNT')..' '..B.FmtMult(B.hunt.chance)..'%  '..B.Clock(B.HuntRemaining()),BLUE) end
 if st.stage then hchip(T('AdminStageN','Stage')..' '..st.stage,STAGE_COL[clamp(st.stage,1,5)]) end
 hchip(tostring(st.players)..' '..T('AdminOnlineShort','online'),GREEN)
 self:key({x=self.width-56,y=16,w=40,h=34},'X',function() A.Close() end,'red',nil,nil,'close')
 self:drawRect(14,self.top-8,self.width-28,1,.7,Skin.EDGE[1],Skin.EDGE[2],Skin.EDGE[3])
 -- rail
 for i,s in ipairs(A.Sections()) do
  local def=A.SEC[s];local rr={x=14,y=self.top+(i-1)*54,w=186,h=48}
  local on=self.sec==s;local over=self:hit(rr,function() self:go(s) end,'sec'..s)
  Skin.Rounded(self,rr.x,rr.y,rr.w,rr.h,8,on and {.08,.22,.15} or (over and {.04,.10,.07} or {.02,.045,.034}),1)
  if on then self:drawRect(rr.x,rr.y+8,3,rr.h-16,1,GOLD[1],GOLD[2],GOLD[3]) end
  self:icon(def[3],rr.x+12,rr.y+10,28,on and GOLD or (over and GREEN or Skin.MUTED))
  self:text(T(def[1],def[2]),rr.x+50,rr.y+(rr.h-lh(UIFont.Medium))/2,on and Skin.IVORY or Skin.MUTED,UIFont.Medium,rr.w-58)
 end
 -- the section
 local area={x=214,y=self.top,w=self.width-228,h=self.height-self.top-44}
 local f=A.DRAW[self.sec];if f then local ok,err=pcall(f,self,area);if not ok then self.status=tostring(err) end end
 if self.edit and self.edit.e and not self.placed['num_'..self.edit.id] then self:commitEdit() end   -- 1.0.10: the typed number left the screen
 -- text fields not placed this frame are hidden
 for id,e in pairs(self.fields) do if not self.placed[id] and e.setVisible then if e.unfocus and e:isVisible() then pcall(e.unfocus,e) end;e:setVisible(false) end end   -- 1.0.11: a hidden field gives back the keyboard
 -- footer: what is under the mouse, the last answer, the key
 local tip
 for i=#self.hits,1,-1 do local h=self.hits[i];if h.tip and inside(self.mx,self.my,h.r) then tip=h.tip;break end end
 local tipText=tip and (S.BY_KEY[tip] and (cfg(tip)..'  -  '..T('ConfigTip_'..tip,'')) or tip)
 local P=safe(PS)
 local msg=tipText or self.status or (C.message and T(C.message,C.message)) or (P and P.admin and P.admin.message and now()-(P.admin.messageAt or -100)<6 and P.admin.message) or T('AdminKeyHint','Shift + F7 opens this panel by default (Options > Key Bindings > Survivor PDA).')
 self:drawRect(14,self.height-38,self.width-28,1,.5,Skin.EDGE[1],Skin.EDGE[2],Skin.EDGE[3])
 self:text(msg,18,self.height-30,tipText and Skin.TEXT or GOLD,UIFont.Small,self.width-36)
 -- settings: send the burst; after a save the server's values come back
 self:flush()
 self:resync()
end
function A:hitAt(x,y) for i=#self.hits,1,-1 do local h=self.hits[i];if inside(x,y,h.r) then return h end end end
function A:onMouseDown(x,y)
 if self.edit and self.edit.e then self:commitEdit() end   -- 1.0.10: a click elsewhere takes the typed number
 local h=self:hitAt(x,y)
 if h then self.down=h.key;return true end
 if y<self.top-10 then self.dragging={x=getMouseX()-self:getX(),y=getMouseY()-self:getY()} end
 return true
end
function A:onMouseUp(x,y)
 local key=self.down;self.down=nil;self.dragging=nil
 local h=self:hitAt(x,y)
 if h and h.key==key then local ok,err=pcall(h.fn);if not ok then self.status=tostring(err) end
  local okP,D=pcall(require,'PRPGE_PDA');if okP and type(D)=='table' and D.Sound then pcall(D.Sound,'Key') end end
 return true
end
function A:onMouseUpOutside() self.down=nil;self.dragging=nil;return true end
function A:onMouseMove() if self.dragging then self:setX(getMouseX()-self.dragging.x);self:setY(getMouseY()-self.dragging.y) end;return true end
function A:onMouseMoveOutside() return self:onMouseMove() end
function A:onMouseWheel(d)
 if self.edit and self.edit.e then self:commitEdit() end
 for _,w in ipairs(self.wheel or {}) do if inside(self.mx,self.my,w.r) then self.scroll[w.id]=math.max(0,(self.scroll[w.id] or 0)+(d>0 and 1 or -1));return true end end
 return true
end
-- not known yet (just joined, a role given in game): ask the server and open when it says admin
A.pending=nil
function A.Ask(p)
 if single() or not p then return nil end
 A.pending=getTimestampMs and getTimestampMs() or 0;C.Request(p);return nil
end
function A.OnSnapshot(module,command,args)
 if module~='PRPGESettings' or command~='Snapshot' or not A.pending then return end
 local t=getTimestampMs and getTimestampMs() or 0;local asked=A.pending;A.pending=nil
 if type(args)=='table' and args.admin==true and t-asked<10000 and not A.instance then C.admin=true;A.Open(player()) end
end
if Events and Events.OnServerCommand then Events.OnServerCommand.Add(A.OnSnapshot) end
function A.Open(p)
 p=p or player();if not p then return nil end
 if not A.Allowed() then return A.Ask(p) end
 -- opened from the PDA: the PDA goes away, the panel takes its place
 local ui=RPGSkillTreeUI and RPGSkillTreeUI.instance
 if ui then local ok,D=pcall(require,'PRPGE_PDA');if ok and type(D)=='table' then if D.HardClose then pcall(D.HardClose,ui) elseif D.Close then pcall(D.Close,ui) end end end
 if A.instance and not A.Live(A.instance,p) then A.Drop() end   -- 1.0.12: a panel left from the survivor before
 if A.instance then A.instance:bringToTop();return A.instance end
 local core=getCore();local w=math.min(1440,core:getScreenWidth()-40);local h=math.min(860,core:getScreenHeight()-50)
 local self=A:new((core:getScreenWidth()-w)/2,(core:getScreenHeight()-h)/2,w,h)
 self:initialise();self:instantiate();self.player=p;self.moveWithMouse=false;self.keepOnScreen=false
 self.backgroundColor={r=0,g=0,b=0,a=0};self.borderColor={r=0,g=0,b=0,a=0}
 self.top=92;self.sec='dashboard';self.hits={};self.wheel={};self.scroll={};self.fields={};self.placed={};self.cat={};self.found={};self.lastQ={};self.lastCat={}
 self.draft=S.Snapshot();self.seenRev=S.revision;self.pending={};self.sent={}
 self:addToUIManager();A.instance=self
 C.Request(p)
 local B=boxes();if B and B.RequestPermission and not single() then pcall(B.RequestPermission,p) end
 if B and not single() then pcall(sendClientCommand,p,'RPGSkillTree','BoxAdminList',{}) end
 return self
end
function A.Close() local i=A.instance;A.instance=nil;if i then i:removeFromUIManager() end end
-- 1.0.12 (Workshop report: no admin panel for the second survivor of a single-player save): a panel is live only for
-- the survivor it was opened for, while it is on screen and in the game's UI list; any other one is dropped
function A.Live(w,p)
 if not w then return false end
 if p and w.player and w.player~=p then return false end
 local ok,v=pcall(function() return w:isVisible() end);if ok and v==false then return false end
 if w.javaObject and UIManager and UIManager.getUI then
  local okL,l=pcall(UIManager.getUI)
  if okL and l and l.contains then local okC,c=pcall(function() return l:contains(w.javaObject) end);if okC and c==false then return false end end
 end
 return true
end
function A.Drop() local i=A.instance;A.instance=nil;if i then pcall(function() i:removeFromUIManager() end) end end
function A.Toggle(p) p=p or player();if A.instance and A.Live(A.instance,p) then A.Close() else A.Drop();A.Open(p) end end
if Events then
 if Events.OnPlayerDeath then Events.OnPlayerDeath.Add(function(p) if A.instance and (p==nil or A.instance.player==p) then A.Drop() end end) end
 if Events.OnCreatePlayer then Events.OnCreatePlayer.Add(function(_,p) if A.instance and p and A.instance.player~=p then A.Drop() end end) end
end
-- 1.0.10: the answer to "Load saved boxes" (server/PRPGE_BoxFileServer.lua)
function A.BoxFileResult(args)
 local i=A.instance;if not i or type(args)~='table' then return end
 if args.ok then
  i.status=string.format(T('AdminBoxFileLoaded','Loaded %s boxes from the saved file.'),tostring(args.n or 0))
  if (tonumber(args.skipped) or 0)>0 then i.status=i.status..'  '..string.format(T('AdminBoxFileSkipped','Left out: %s (items missing in this game or chances that do not add up).'),tostring(args.skipped)) end
 elseif args.code=='none' then i.status=T('AdminBoxFileNone','No saved boxes yet: the file is written when a box is changed.')
 else i.status='ERROR: '..T('AdminBoxFileBad','The saved file has no usable box.') end
end
if Events and Events.OnServerCommand then
 Events.OnServerCommand.Add(function(module,command,args) if module=='PRPGEBoxFile' and command=='Result' then A.BoxFileResult(args) end end)
end
if Events and Events.OnServerCommand then Events.OnServerCommand.Add(function(module,command,args)
 if module~='PRPGEAdmin' or command~='Result' or type(args)~='table' then return end
 if args.command~='ALifeJob' and args.command~='ALifeJobClear' then return end
 local i=A.instance;if not i then return end
 if args.ok then i.status=args.command=='ALifeJob' and T('ALJT_sending','Invitation sent: check the PDA mail.') or T('AdminDone','Done.')
 else i.status='ERROR: '..T(tostring(args.message),tostring(args.message)) end
end) end
PRPGE_AdminConsole=A
return A
