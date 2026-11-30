-- Survivor PDA 1.0.9: the SURVIVOR.NET BANK page (opened with the BANK key on the Dossier). Four views:
--   ACCOUNT  - deposit and withdraw the world's money (fee), the daily interest, the account history;
--   MARKET   - the trader companies' shares: prices of the last two in-game days, news, buy and sell;
--   MYSTERY BOXES - boxes bought from the account (prices set by the admins);
--   CASINO   - the LUCKY SURVIVOR slot machine (the server rolls the reels; this page animates them).
-- Nothing is decided here: every action is a request to server/PRPGE_BankServer.lua, which sends the new state back.
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
pcall(require,'ISUI/ISTextEntryBox')
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local BD=require 'PRPGE_BankData'
local TC=require 'PRPGE_TradersClient'
local Cur=require 'PRPGE_Currency'
local B={MODULE='PRPGEBank',state=nil,view='account',amt=0,sel='MD',qty=1,bet=10,spin=nil,fx={},boxPage=1}
local P=PDA.P
local gold={1,.83,.40};local red={1,.36,.30};local green={.40,.92,.55};local amber={1,.70,.26}
PDA.PAGE_MIN.bank=640
local function now() return (getTimestampMs and getTimestampMs() or 0)/1000 end
local function clamp(v,a,b) return math.max(a,math.min(b,v)) end
-- never % in this file: the game's Lua gets a % b wrong once a passes about 2^31 (the game clock does: 'floor(t*4) % 3'
-- gave 730705059 and the slot machine built a string that long - the game froze) and keeps the sign of a negative a
local function mod(a,b) return a-math.floor(a/b)*b end
B.Mod=mod
local function tm() return getTextManager() end
local function ts() return PDA.TextScale and PDA.TextScale() or 1 end
local function width(s,font) return tm():MeasureStringX(font or UIFont.Small,tostring(s))*ts() end
local function lh(font) return tm():MeasureStringY(font or UIFont.Small,'Ag')*ts() end
local function inside(x,y,r) return r and x>=r.x and y>=r.y and x<r.x+r.w and y<r.y+r.h end
local function T(key,fallback)
 local ok,s=pcall(getText,'UI_PRPGE_'..key);if ok and type(s)=='string' and s~='UI_PRPGE_'..key then return s end;return fallback
end
B.T=T
local function F(key,fallback,...) local ok,s=pcall(string.format,T(key,fallback),...);return ok and s or T(key,fallback) end
-- text never shrinks below 85 % (longer text is cut with "...")
local cuts,ncuts={},0
local function chop(s) local i=#s;while i>1 and s:byte(i)>=128 and s:byte(i)<192 do i=i-1 end;return s:sub(1,i-1) end
local function line(ui,s,x,y,maxW,c,font,a)
 if not maxW or maxW~=maxW or maxW<8 then return 0 end   -- no room: nothing (never a zero or negative zoom)
 s=tostring(s);local w=width(s,font);local sc=w>maxW and maxW/math.max(1,w) or 1
 if sc<.85 and maxW>0 then
  local k=s..'|'..math.floor(maxW)..'|'..tostring(font)..'|'..ts();local cut=cuts[k]
  if not cut then
   cut=s;while #cut>1 and width(cut..'...',font)*.85>maxW do cut=chop(cut) end
   cut=cut..'...';if ncuts>600 then cuts,ncuts={},0 end;cuts[k]=cut;ncuts=ncuts+1
  end
  s=cut;w=width(s,font);sc=math.min(1,maxW/math.max(1,w))
 end
 sc=math.max(.3,sc);ui:drawTextZoomed(s,x,y,sc*ts(),c[1],c[2],c[3],a or 1,font or UIFont.Small);return sc
end
local function right(ui,s,x,y,maxW,c,font,a) local w=math.min(width(s,font),maxW);return line(ui,s,x-w,y,maxW,c,font,a) end
local function centre(ui,s,cx,y,maxW,c,font,a) local w=math.min(width(s,font),maxW);return line(ui,s,cx-w/2,y,maxW,c,font,a) end
local Words=require 'PRPGE_Words'
-- words wrapped to a width (kept between frames: the page draws every frame)
local wraps,nwraps={},0
local function wrap(s,maxW,font,maxLines)
 local k=s..'|'..math.floor(maxW)..'|'..tostring(font)..'|'..ts()..'|'..tostring(maxLines);local hit0=wraps[k];if hit0 then return hit0 end
 local out,cur={},''
 local ws,js=Words.Split(s)
 for i,word in ipairs(ws) do
  local cand=cur=='' and word or cur..js[i]
  if cur~='' and width(cand,font)>maxW then out[#out+1]=cur;cur=word else cur=cand end
 end
 if cur~='' then out[#out+1]=cur end
 if maxLines and #out>maxLines then while #out>maxLines do table.remove(out) end;out[maxLines]=out[maxLines]..'...' end
 if nwraps>300 then wraps,nwraps={},0 end;wraps[k]=out;nwraps=nwraps+1
 return out
end
local function para(ui,s,x,y,maxW,c,font,maxLines)
 local lines=wrap(tostring(s),maxW,font,maxLines)
 for i,l in ipairs(lines) do line(ui,l,x,y+(i-1)*(lh(font)+2),maxW,c,font) end
 return #lines*(lh(font)+2)
end
local icons={}
local function glyph(ui,name,x,y,s,c,a)
 if icons[name]==nil then icons[name]=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_Info'..name..'.png') or false end
 if icons[name] then ui:drawTextureScaled(icons[name],x,y,s,s,a or 1,c[1],c[2],c[3]) end
end
B.Glyph=glyph
-- a soft round glow (the PDA's own texture, tinted)
local glowTex=nil
function B.Glow(ui,cx,cy,rr,c,a)
 if glowTex==nil then glowTex=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_PDA_Glow.png') or false end
 if glowTex then ui:drawTextureScaled(glowTex,cx-rr,cy-rr,2*rr,2*rr,a,c[1],c[2],c[3]) end
end
local function item(ui,full,x,y,s,a) local tex=TC.ItemIcon(full);if tex then TC.DrawIcon(ui,tex,x,y,s,a);return true end;return false end
-- a reel symbol: the item's icon, or (an item the game does not have) a coloured tile with its letter
local SYMCOL={C={.86,.14,.18},L={.95,.86,.25},G={.56,.30,.78},W={.30,.75,.36},B={1,.74,.20},R={.90,.70,.22},D={.45,.85,1}}
local function symbol(ui,k,x,y,s,a)
 local sym=BD.SYMBOLS[k];if sym and item(ui,sym.item,x,y,s,a) then return end
 local c=SYMCOL[k] or P.accent;Skin.Rounded(ui,x+s*.1,y+s*.1,s*.8,s*.8,s*.18,c,a or 1)
 centre(ui,k,x+s/2,y+(s-lh(UIFont.Medium))/2,s,{1,1,1},UIFont.Medium,a)
end
-- a symbol on the drum: the part past the window's top or bottom edge is squashed into the window (the drum turns
-- away), so nothing draws outside it - no stencil (a stencil inside the scrolled page's own one broke the game)
local function drum(ui,k,x,y,s,a,top,bot)
 local y1=math.max(y,top);local y2=math.min(y+s,bot);local h=y2-y1;if h<3 then return end
 if h>=s-.5 then return symbol(ui,k,x,y,s,a) end
 local sym=BD.SYMBOLS[k];local tex=sym and TC.ItemIcon(sym.item)
 local sx=s*(.55+.45*h/s);local dx=x+(s-sx)/2   -- narrower as it turns away
 if tex then ui:drawTextureScaled(tex,dx,y1,sx,h,a or 1,1,1,1)
 else local c=SYMCOL[k] or P.accent;Skin.Rounded(ui,dx+sx*.1,y1,sx*.8,h,math.min(h/2,s*.18),c,a or 1) end
end
local function commas(n) local s=tostring(math.floor(math.abs(n)+.5));local out=s:reverse():gsub('(%d%d%d)','%1,'):reverse();if out:sub(1,1)==',' then out=out:sub(2) end;return out end
function B.Money(n) n=tonumber(n) or 0;return (n<0 and '-$' or '$')..commas(n) end
local money=B.Money
local function price(p) return string.format('$%.2f',tonumber(p) or 0) end
local function pctText(v) v=(tonumber(v) or 0)*100;return string.format('%s%.1f%%',v>=0 and '+' or '',v) end
local function key(ui,r,label,on,hover,c,disabled)
 c=disabled and P.muted or c or P.accent
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,6,on and P.buttonHover or hover and not disabled and P.button or P.screen,1)
 ui:drawRectBorder(r.x,r.y,r.w,r.h,disabled and .2 or on and .95 or hover and .75 or .4,c[1],c[2],c[3])
 if on then ui:drawRect(r.x+4,r.y+r.h-3,r.w-8,2,1,c[1],c[2],c[3]) end
 centre(ui,label,r.x+r.w/2,r.y+(r.h-lh())/2,r.w-10,disabled and P.muted or on and P.text or c,nil,disabled and .5 or 1)
end
local function hit(ui,r,fn,quiet) ui._bkHits[#ui._bkHits+1]={r=r,fn=fn,quiet=quiet} end
local function button(ui,r,label,fn,c,disabled,on,mx,my)
 key(ui,r,label,on,inside(mx,my,r),c,disabled);if not disabled then hit(ui,r,fn) end
end
----------------------------------------------------------------------------
-- Server link.
----------------------------------------------------------------------------
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function player() return getSpecificPlayer and getSpecificPlayer(0) or nil end
B.queue={}
function B.Ask(command,args)
 local p=player();if not p then return false end
 args=args or {};args.rev=B.rev;args.mh=B.mh   -- the market history comes again only when it changed (1.0.9: only the hours missed)
 if single() then
  if command~='Sync' then B.queue[#B.queue+1]={command,args};return true end   -- done at the start of the next frame
  return PRPGE_SP_Bank and PRPGE_SP_Bank(p,command,args) or false
 end
 if sendClientCommand then sendClientCommand(p,B.MODULE,command,args or {});return true end
 return false
end
local syncAt=-100
function B.Sync(force,every) local t=now();if not force and t-syncAt<(every or 15) then return false end;syncAt=t;return B.Ask('Sync',{}) end   -- 1.0.10: faster on the market
local function sound(name) if PDA.Sound then PDA.Sound(name) end end
B.HANDLERS={
 State=function(a)
  a.at=now();if type(a.currency)=='table' then Cur.client=a.currency end
  a.co=type(a.co)=='table' and a.co or {};a.boxes=type(a.boxes)=='table' and a.boxes or {};a.log=type(a.log)=='table' and a.log or {}
  -- the price history: kept from the last full copy when the market did not move since
  -- 1.0.9: or the hours (and days) missed, added to the copy kept (the oldest ones drop off like on the server)
  local old={};for _,c in ipairs(B.state and B.state.co or {}) do old[c.id]=c end
  local tail=type(a.tail)=='table' and a.tail or nil;local tailOk=true
  for _,c in ipairs(a.co) do
   local o=old[c.id]
   for _,k in ipairs({'hh','hx','hn','dd','ddx','ddn','vh','vd'}) do   -- 1.0.10: the volumes too
    if a.full and type(c[k])=='table' then c[k]=c[k]
    elseif tail and o and type(o[k])=='table' and type(c[k])=='table' then
     local keep=(k=='hh' or k=='hx' or k=='hn' or k=='vh') and BD.HOURS or BD.DAYS;local src=o[k];local add=c[k];local out={}
     local from=math.max(1,#src+#add-keep+1)
     for i=from,#src do out[#out+1]=src[i] end
     for i=math.max(1,from-#src),#add do out[#out+1]=add[i] end
     c[k]=out
    else c[k]=o and o[k] or {};if tail then tailOk=false end end
   end
  end
  if a.full then B.rev=a.rev;B.mh=a.mhour
  elseif tail then if tailOk then B.rev=a.rev;B.mh=a.mhour else B.rev=nil;B.mh=nil end
  elseif B.rev==nil then B.rev=a.rev;B.mh=a.mhour
  elseif a.rev~=B.rev then B.rev=nil;B.mh=nil end   -- a copy from before: ask for everything next time
  B.state=a
 end,
 -- 1.0.10: a transfer reached you, someone asks you for money, or your request was declined (the new state follows)
 Transfer=function(a)
  local k=tostring(a.k or '');local who=tostring(a.n or '?');local msg
  if k=='in' then msg=F('BankXferGot','%s sent you %s',who,money(a.a));sound('BankCoin');B.burst(nil,nil,14,'Coin')
  elseif k=='rq' then msg=F('BankXferAsked','%s asks you for %s',who,money(a.a));sound('MailSent')
  else msg=F('BankXferDeclined','%s declined your request for %s',who,money(a.a));sound('Deny') end
  B.Status(msg,k~='no');B.notice={k=k,msg=msg,at=now()}
 end,
 -- the shared jackpot (multiplayer: sent to everyone when it changes)
 Jackpot=function(a) if B.state and tonumber(a.jp) then B.state.jackpot=tonumber(a.jp) end end,
 JackpotWon=function(a)
  local msg=F('BankJackpotNews','%s won the JACKPOT: %s',tostring(a.n or '?'),money(a.a))
  if B.state and tonumber(a.jp) then B.state.jackpot=tonumber(a.jp) end
  if B.spin then B.spin.news=msg else B.Status(msg,true) end   -- your own: after your reels stop
 end,
 Result=function(a)
  local info=type(a.info)=='table' and a.info or {}
  if a.op=='Spin' then
   local s=B.spin
   if s and not s.result then if a.ok then s.result=info;s.resultAt=now() else s.failed=tostring(a.code);s.resultAt=now() end end
   if not a.ok then B.Status(T(tostring(a.code),tostring(a.code)),false);sound('Deny') end
   return
  end
  local msg=T(tostring(a.code),tostring(a.code))
  if not a.ok and a.op=='Players' then B.players={} end
  if a.ok then
   if a.op=='Deposit' or a.op=='Withdraw' then msg=msg..': '..money(info.amount)..((tonumber(info.fee) or 0)>0 and ('  ('..F('BankFeeOnly','fee %s',money(info.fee))..')') or '');sound('BankCoin')
   elseif a.op=='Buy' then msg=msg..': '..tostring(info.n)..' x '..TC.Business(info.co)..'  -'..money(info.cost);sound('TradeBuy')
   elseif a.op=='Sell' then msg=msg..': '..tostring(info.n)..' x '..TC.Business(info.co)..'  +'..money(info.gain);sound('TradeSell')
   elseif a.op=='Open' then B.creating={t0=now()};B.view='account';sound('BankCoin');return
   elseif a.op=='Players' then B.players=type(info.players)=='table' and info.players or {};return
   elseif a.op=='BuyBox' then
    B.shop.sel=nil;B.shop.step=nil;B.shop.mode=nil
    if info.mode=='open' then sound('TradeBuy');B.OpenNow(info);return end
    if info.mode=='gift' then
     B.anim={kind='gift',at=now(),item=info.item,to=info.to,toName=B.shop.toName};sound('MailSent')
     if B.fields.giftMsg then pcall(function() B.fields.giftMsg:setText('') end) end
     msg=F('BankGiftSent','Gift sent to %s',tostring(B.shop.toName or info.to or ''))
    else B.anim={kind='deliver',at=now(),item=info.item};sound('TradeBuy');msg=T('BankDelivered','Delivered to your inventory') end
   elseif a.op=='Orders' then msg=(info.stop or info.take) and T('BankOrdersOk','Orders set') or T('BankOrdersOff','Orders removed');sound('Key')
   elseif a.op=='Limit' or a.op=='Cancel' then sound(a.op=='Limit' and 'TradeBuy' or 'Key')   -- 1.0.10
   elseif a.op=='Send' or a.op=='PayReq' then   -- 1.0.10: transfers
    msg=F('BankSentTo','%s sent to %s',money(info.n),tostring(info.name or info.to or ''))..((tonumber(info.fee) or 0)>0 and ('  ('..F('BankFeeOnly','fee %s',money(info.fee))..')') or '')
    sound('BankCoin');B.burst(nil,nil,14,'Coin');if B.xf then B.xf.n=0 end;if B.fields.xferNote then pcall(function() B.fields.xferNote:setText('') end) end
   elseif a.op=='Request' then msg=F('BankRequested','You asked %s for %s',tostring(info.name or ''),money(info.n));sound('MailSent');if B.xf then B.xf.n=0 end
    if B.fields.xferNote then pcall(function() B.fields.xferNote:setText('') end) end
   elseif a.op=='Decline' or a.op=='Unrequest' then sound('Key') end
  else sound('Deny') end
  B.Status(msg,a.ok==true)
 end,
}
function B.Status(s,ok) B.status=s;B.statusOk=ok;B.statusAt=now() end
function B.OnServer(module,command,args)
 if module~=B.MODULE or type(args)~='table' then return end
 local h=B.HANDLERS[command];if h then local ok,err=pcall(h,args);if not ok then print('[PRPGE Bank] '..tostring(err)) end end
end
if Events and Events.OnServerCommand then Events.OnServerCommand.Add(B.OnServer) end
-- the world's money carried (read once a second: the Dossier and this page draw every frame)
local cash,cashAt=0,-100
function B.Carried()
 local t=now();if t-cashAt<1 then return cash end;cashAt=t
 local p=player();local ok,v=pcall(Cur.Value,p,Cur.Spec(nil));cash=ok and tonumber(v) or 0;return cash
end
-- the balance on screen: during a spin the bet is taken and the win only shows once the reels stop (then counts up)
function B.Balance()
 local s=B.state;if not s or not s.opened then return nil end
 local sp=B.spin;if sp then return sp.bal0-sp.bet end
 local CZ=PRPGE_PDACasino;local fz=CZ and CZ.Frozen and CZ.Frozen();if fz then return fz end   -- 1.0.11: the wheel shows its prize when it stops
 local FG=PRPGE_PDAForge;local ff=FG and FG.Frozen and FG.Frozen();if ff then return ff end   -- 1.0.12: the forge shows its result when the try ends
 local w=B.win;local t=now()
 local bal=tonumber(s.bal) or 0
 if w and w.amount>0 and w.from and t-w.at<1.2 then return w.from+math.floor((bal-w.from)*clamp((t-w.at)/1.2,0,1)) end
 return tonumber(s.bal) or 0
end
function B.Jackpot() local s=B.state;if not s then return 0 end;if B.spin and B.spin.jp0 then return B.spin.jp0 end;return tonumber(s.jackpot) or 0 end
function B.CurrencyLabel()
 local spec=Cur.Spec(nil);if Cur.IsDefault(spec) then return nil end
 return F('BankCurrencyLine','Money: %s (%s each)',TC.ItemName(spec.item),money(spec.value))
end
----------------------------------------------------------------------------
-- Little effects: coins (or boxes) flying up and fading.
----------------------------------------------------------------------------
function B.burst(x,y,n,icon)
 B.fx.pending={n=n or 10,icon=icon or 'Coin',x=x,y=y}
end
local function drawFx(ui,cx,cy,dt)
 local pend=B.fx.pending
 if pend then
  B.fx.pending=nil;local list=B.fx.list or {};B.fx.list=list
  for _=1,pend.n do
   if #list>=70 then break end
   list[#list+1]={x=pend.x or cx,y=pend.y or cy,vx=(ZombRandFloat and ZombRandFloat(-1,1) or 0)*180,vy=-(160+(ZombRandFloat and ZombRandFloat(0,1) or .5)*260),life=1.4,spin=ZombRand and ZombRand(4) or 0,icon=pend.icon}
  end
 end
 local list=B.fx.list;if not list or #list==0 then return end
 local i=1
 while i<=#list do
  local f=list[i];f.life=f.life-dt
  if f.life<=0 then table.remove(list,i)
  else
   f.vy=f.vy+520*dt;f.x=f.x+f.vx*dt;f.y=f.y+f.vy*dt
   local s=18+4*math.sin((f.life+f.spin)*9)
   glyph(ui,f.icon,f.x-s/2,f.y-s/2,s,gold,clamp(f.life/1.4,0,1))
   i=i+1
  end
 end
end
----------------------------------------------------------------------------
-- ACCOUNT.
----------------------------------------------------------------------------
local AGO={gm='BankLog_gm',lbuy='BankLog_lbuy',lsell='BankLog_lsell',dep='BankLog_dep',wd='BankLog_wd',int='BankLog_int',buy='BankLog_buy',sell='BankLog_sell',box='BankLog_box',bet='BankLog_bet',win='BankLog_win',forge='BankLog_forge',wheel='BankLog_wheel',bj='BankLog_bj',pachi='CZ_pachinko',roulette='CZ_roulette',poker='CZ_poker',dice='CZ_dice',mend='FG_tab_mend',pawn='PW_title',mkbuy='MK_log_buy',mksell='MK_log_sell',mkhold='MK_log_hold',mkback='MK_log_back',mkfee='MK_log_fee',tradefee='TrdLogFee',weave='FG_tab_weave',stitch='FG_tab_stitch',stop='BankLog_stop',take='BankLog_take',tin='BankLog_tin',tout='BankLog_tout'}
local LOGICON={gm='Server',lbuy='Chart',lsell='Chart',dep='Coin',wd='Coin',int='Chart',buy='Chart',sell='Chart',box='Parcel',bet='Slots',win='Slots',wheel='Slots',bj='Slots',pachi='Slots',roulette='Slots',poker='Slots',dice='Slots',mend='Forge',pawn='Pawn',mkbuy='Pawn',mksell='Pawn',mkhold='Pawn',mkback='Pawn',mkfee='Pawn',tradefee='Transfer',weave='Forge',stitch='Heart',forge='Forge',stop='Chart',take='Chart',tin='Transfer',tout='Transfer'}
local function ago(h)
 local d=math.max(0,(TC.Hours and TC.Hours() or 0)-(tonumber(h) or 0))
 if d<1 then return T('BankNow','now') elseif d<24 then return F('BankAgoH','%s h ago',math.floor(d)) end
 return F('BankAgoD','%s d ago',math.floor(d/24))
end
local function logText(e)
 local k=AGO[e.k] or 'BankLog_dep'
 if e.k=='buy' or e.k=='sell' or e.k=='stop' or e.k=='take' or e.k=='lbuy' or e.k=='lsell' then return F(k,'%s',TC.Business(tostring(e.x))) end
 if e.k=='box' or e.k=='tin' or e.k=='tout' then return F(k,'%s',tostring(e.x or '')) end
 return T(k,e.k)
end
-- a text box on the page: the game's own ISTextEntryBox as a top-level element placed every frame over the PDA (a child of
-- the PDA would draw under it); hidden as soon as the page stops placing it (PRPGE_PDAContacts does the same)
B.fields={}
local function field(id,maxLen)
 local e=B.fields[id];if e then return e end
 local ok=pcall(function()
  e=ISTextEntryBox:new('',0,0,120,24);e:initialise();e:instantiate()
  e.keepOnScreen=false;e.background=true
  e.backgroundColor={r=P.well[1],g=P.well[2],b=P.well[3],a=1};e.borderColor={r=gold[1],g=gold[2],b=gold[3],a=1}
  if maxLen and e.setMaxTextLength then e:setMaxTextLength(maxLen) end
  local pre=e.prerender
  e.prerender=function(self,...)
   if now()-(self._placedAt or -100)>.25 then self:setVisible(false);if self.unfocus then pcall(self.unfocus,self) end;return end
   if pre then return pre(self,...) end
  end
  e:addToUIManager();e:setVisible(false)
 end)
 if not ok then e=nil end
 B.fields[id]=e;return e
end
local function place(e,owner,r)
 if not e then return end
 e._placedAt=now()
 local ax,ay=owner:getAbsoluteX()+r.x,owner:getAbsoluteY()+r.y
 if e.width~=r.w or e.height~=r.h then e:setWidth(r.w);e:setHeight(r.h) end
 if e.x~=ax or e.y~=ay then e:setX(ax);e:setY(ay) end
 if not e:isVisible() then e:setVisible(true) end
 if UIManager and UIManager.getUI and e.javaObject and owner.javaObject then
  local ok,list=pcall(UIManager.getUI)
  if ok and list and list.indexOf then
   local ei,oi=list:indexOf(e.javaObject),list:indexOf(owner.javaObject)
   if ei>=0 and oi>=0 and ei<oi and e.bringToTop then e:bringToTop() end
  end
 end
end
local function fieldText(e) if not e then return '' end;local ok,s=pcall(function() return e:getText() end);return ok and tostring(s or '') or '' end
local function setFieldText(e,s) if e then pcall(function() e:setText(s or '') end) end end
local function holder() local s=B.state or {};return tostring(s.name or '') end
local function acctNo() local s=B.state or {};return tostring(s.no or 'SN-00000000') end
----------------------------------------------------------------------------
-- Opening the account: the offer (pay the fee from the money carried), then the account being created.
----------------------------------------------------------------------------
local function onboarding(ui,area,mx,my,t)
 local s=B.state;local fee=tonumber(s.openFee) or 100;local cash=B.Carried();local can=cash>=fee;local anim=PDA.Animated()
 PDA.Panel(ui,area.x,area.y,area.w,area.h,P.edge)
 -- everything is sized from the room the page has: two columns when it is wide, one when it is narrow
 local pad=clamp(math.floor(math.min(area.w,area.h)*.04),12,40)
 local box={x=area.x+pad,y=area.y+pad,w=area.w-2*pad,h=area.h-2*pad}
 local wide=box.w>=860
 local lw=wide and math.floor(box.w*.36) or 0;local gap=wide and pad or 0
 local col={x=box.x+lw+gap,w=box.w-lw-gap}
 local big=width(T('BankOpenTitle','Open your SURVIVOR.NET BANK account'),UIFont.Large)<=col.w and lh(UIFont.Large)*5<box.h*.5
 local tfont=big and UIFont.Large or UIFont.Medium
 -- heights: title, subtitle, the perks, the fee, the key
 local titleH=lh(tfont)+6
 local subLines=wrap(T('BankOpenSub','One account in your name for everything the bank does. Your money stays yours, even after your survivor dies.'),col.w,UIFont.Small,2)
 local subH=#subLines*(lh()+2)
 local feeH=lh(UIFont.Medium)+lh()+22;local keyH=clamp(math.floor(box.h*.10),44,70)
 local cols=col.w>=560 and 2 or 1;local perks={{'Coin','BankPerk1','Deposit and withdraw with a small fee, and earn interest every day'},{'Chart','BankPerk2','Trade shares of the eight trader companies'},
  {'Trader','BankPerk3','Pay traders straight from your account'},{'Parcel','BankPerk4','Buy Mystery Boxes, open them at once or gift them'},{'Slots','BankPerk5','Try your luck at the LUCKY SURVIVOR slot machine'}}
 local rows=math.ceil(#perks/cols);local g=clamp(math.floor(box.h*.018),6,14)
 local fixed=titleH+subH+feeH+keyH+g*5
 local tileH=clamp(math.floor((box.h-fixed-(rows-1)*g)/rows),lh()+14,clamp(math.floor(box.h*.13),lh()*2+16,96))
 local total=fixed+rows*tileH+(rows-1)*g
 local y=box.y+math.max(0,math.floor((box.h-total)/2))
 -- the emblem and a blank card, centred in the left column
 if wide then
  local es=clamp(math.floor(math.min(lw*.62,box.h*.40)),80,260);local cw=math.min(lw-20,math.floor(es*1.55));local ch=math.floor(cw*.58)
  local gh=es+g*3+ch;local cy0=box.y+math.floor((box.h-gh)/2);local cx=box.x+lw/2;local ecy=cy0+es/2
  local k=anim and (.5+.5*math.sin(t*2)) or .6
  B.Glow(ui,cx,ecy,es*(.95+.05*k),gold,.55+.25*k)
  Skin.Rounded(ui,cx-es*.42,ecy-es*.42,es*.84,es*.84,es*.42-2,{.08,.06,.01},1);glyph(ui,'Bank',cx-es*.28,ecy-es*.30,es*.56,gold)   -- (radius a little under half: no seam)
  if anim then for q=0,5 do local a=t*.7+q*1.047;local rr=es*.56;local sx=cx+math.cos(a)*rr;local sy=ecy+math.sin(a)*rr;local z=3+2*math.sin(t*3+q);ui:drawRect(sx-z/2,sy-z/2,z,z,.8,gold[1],gold[2],gold[3]) end end
  local cdx=cx-cw/2;local cdy=cy0+es+g*3
  Skin.Rounded(ui,cdx+4,cdy+6,cw,ch,14,{0,0,0},.45)
  for i,c in ipairs({{.03,.20,.15},{.04,.24,.17},{.05,.28,.19},{.06,.24,.17}}) do Skin.Rounded(ui,cdx,cdy+(i-1)*ch/4,cw,ch/4+(i<4 and 8 or 0),i==1 and 14 or 6,c,1) end
  ui:drawRectBorder(cdx,cdy,cw,ch,.7,gold[1],gold[2],gold[3])
  if anim then local kk=B.Mod(t,3.5)/3.5;local sx=cdx+kk*(cw+80)-40;if sx>cdx and sx<cdx+cw-20 then ui:drawRect(sx,cdy+4,16,ch-8,.07,1,1,1) end end
  Skin.Rounded(ui,cdx+16,cdy+ch*.30,ch*.30,ch*.22,5,{.88,.72,.32},1)
  line(ui,'SN-**** ****',cdx+16,cdy+ch*.58,cw-30,P.muted,UIFont.Medium);line(ui,holder():upper(),cdx+16,cdy+ch-lh()-10,cw-30,P.text)
 end
 -- the offer
 line(ui,T('BankOpenTitle','Open your SURVIVOR.NET BANK account'),col.x,y,col.w,gold,tfont);y=y+titleH
 for i,l in ipairs(subLines) do line(ui,l,col.x,y+(i-1)*(lh()+2),col.w,P.muted) end;y=y+subH+g
 local tw=math.floor((col.w-(cols-1)*g)/cols)
 for i,row in ipairs(perks) do
  local c0=i-1-math.floor((i-1)/cols)*cols;local r0=math.floor((i-1)/cols)
  local last=(i==#perks) and c0==0 and cols>1;local w=last and col.w or tw
  local tr={x=col.x+c0*(tw+g),y=y+r0*(tileH+g),w=w,h=tileH}
  local hov=inside(mx,my,tr)
  Skin.Rounded(ui,tr.x,tr.y,tr.w,tr.h,8,hov and P.button or P.row,.75);ui:drawRectBorder(tr.x,tr.y,tr.w,tr.h,hov and .6 or .25,gold[1],gold[2],gold[3])
  local ic=math.min(tileH-12,40);local icx=tr.x+8
  Skin.Rounded(ui,icx,tr.y+(tileH-ic)/2,ic,ic,ic/2-2,{.10,.08,.02},1);glyph(ui,row[1],icx+ic*.2,tr.y+(tileH-ic)/2+ic*.2,ic*.6,gold)
  local tx=icx+ic+10;local maxL=math.max(1,math.floor((tileH-6)/(lh()+2)))
  local ls=wrap(T(row[2],row[3]),tr.w-(tx-tr.x)-10,UIFont.Small,math.min(2,maxL))
  local ty=tr.y+(tileH-#ls*(lh()+2))/2
  for j,l in ipairs(ls) do line(ui,l,tx,ty+(j-1)*(lh()+2),tr.w-(tx-tr.x)-10,P.text) end
 end
 y=y+rows*tileH+(rows-1)*g+g
 local fr={x=col.x,y=y,w=col.w,h=feeH}
 Skin.Rounded(ui,fr.x,fr.y,fr.w,fr.h,8,{.06,.05,.01},1);ui:drawRectBorder(fr.x,fr.y,fr.w,fr.h,.7,gold[1],gold[2],gold[3])
 line(ui,T('BankOpenFee','Account opening fee'),fr.x+14,fr.y+10,fr.w*.55,P.muted)
 right(ui,fee>0 and money(fee) or T('BankFree','Free'),fr.x+fr.w-14,fr.y+8,fr.w*.4,gold,UIFont.Medium)
 line(ui,F('BankOpenPaid','Paid once from the money you carry (you carry %s)',money(cash)),fr.x+14,fr.y+fr.h-lh()-8,fr.w-28,can and P.muted or red)
 y=y+feeH+g
 local br={x=col.x,y=y,w=col.w,h=keyH}
 local hov=inside(mx,my,br) and can;local gl=anim and can and (.5+.5*math.sin(t*4)) or 0
 if gl>0 then Skin.Rounded(ui,br.x-3,br.y-3,br.w+6,br.h+6,12,gold,.10+.12*gl) end
 Skin.Rounded(ui,br.x,br.y,br.w,br.h,10,can and (hov and {1,.78,.22} or {.90,.62,.12}) or {.25,.22,.14},1)
 if can and anim then local kk=B.Mod(t,2.4)/2.4;local sx=br.x+8+kk*(br.w-30);ui:drawRect(sx,br.y+5,12,br.h-10,.16,1,1,1) end
 centre(ui,can and (fee>0 and F('BankOpenPay','PAY %s AND OPEN MY ACCOUNT',money(fee)) or T('BankOpenFreeKey','OPEN MY ACCOUNT')) or T('BankOpenNoCash','You do not carry enough money yet'),
  br.x+br.w/2,br.y+(br.h-lh(UIFont.Medium))/2,br.w-20,can and {.2,.08,0} or P.muted,UIFont.Medium)
 if can then hit(ui,br,function() B.Ask('Open',{}) end) end
end
-- the account being created: a secure terminal types the steps (about two seconds), then ACCOUNT CREATED and the welcome
local STEP,CPS=.24,140
local function creating(ui,area,mx,my,t)
 local c=B.creating;local el=t-c.t0
 Skin.Rounded(ui,area.x,area.y,area.w,area.h,10,{.004,.012,.008},.97);ui:drawRectBorder(area.x,area.y,area.w,area.h,.8,gold[1],gold[2],gold[3])
 local lines={T('BankMake1','> SURVIVOR.NET BANK  //  SECURE LINK'),T('BankMake2','> Connecting to the vault server... OK'),
  F('BankMake3','> Account holder: %s',holder():upper()),F('BankMake4','> Username: %s',tostring(B.state.user or '')),
  T('BankMake5','> Password: ')..'********',F('BankMake6','> Account number: %s',acctNo()),T('BankMake7','> Encrypting the vault... OK')}
 local font=(lh(UIFont.Medium)+8)*#lines<area.h*.45 and UIFont.Medium or UIFont.Small
 local lineH=lh(font)+math.max(4,math.floor(area.h*.012))
 local stampH=lh(UIFont.Large)+22;local block=#lines*lineH+24+stampH+lh(UIFont.Medium)+70
 local x0=area.x+math.max(24,math.floor(area.w*.08));local w0=area.w-2*(x0-area.x)
 local y=area.y+math.max(16,math.floor((area.h-block)/2))
 for i,s in ipairs(lines) do
  local st=(i-1)*STEP;if el<st then break end
  local n=math.floor((el-st)*CPS);local shown=s:sub(1,math.min(#s,n))
  line(ui,shown,x0,y,w0,i==#lines and green or P.phosphor,font)
  if n>=#s and (not c.tick or c.tick<i) then c.tick=i;sound('Key') end
  y=y+lineH
 end
 y=area.y+math.max(16,math.floor((area.h-block)/2))+#lines*lineH+8
 local prog=clamp(el/(#lines*STEP+.35),0,1)
 Skin.Rounded(ui,x0,y,w0,12,6,{.05,.12,.08},1);Skin.Rounded(ui,x0,y,w0*prog,12,6,green,1)
 if prog>=1 then
  if not c.done then c.done=t;sound('MissionDone');B.burst(area.x+area.w/2,y-30,30,'Coin') end
  local k=clamp((t-c.done)/.25,0,1);local s=T('BankMakeDone','ACCOUNT CREATED')
  local bw=math.min(w0,width(s,UIFont.Large)*1.3+80);local by=y+24
  Skin.Rounded(ui,area.x+(area.w-bw)/2,by,bw,stampH,10,{.04,.20,.10},.95*k);ui:drawRectBorder(area.x+(area.w-bw)/2,by,bw,stampH,k,green[1],green[2],green[3])
  centre(ui,s,area.x+area.w/2,by+11,bw-20,green,UIFont.Large,k)
  centre(ui,F('BankMakeWelcome','Welcome to SURVIVOR.NET BANK, %s.',holder()),area.x+area.w/2,by+stampH+12,w0,gold,UIFont.Medium,k)
  local cr={x=area.x+area.w/2-110,y=by+stampH+20+lh(UIFont.Medium),w=220,h=42}
  if t-c.done>.3 then button(ui,cr,T('BankMakeGo','ENTER THE BANK'),function() B.creating=nil end,gold,false,false,mx,my) end
  if t-c.done>2.5 then B.creating=nil end
 end
end
B.Onboarding=onboarding;B.Creating=creating
----------------------------------------------------------------------------
-- ACCOUNT: the card, DEPOSIT / WITHDRAW with a keypad, the activity feed.
----------------------------------------------------------------------------
B.pad=nil   -- {mode='dep'|'wd', s='123'}
B.cardBal=nil
local function card(ui,r,t,dt)
 local s=B.state;local bal=tonumber(s.bal) or 0
 B.cardBal=B.cardBal or bal;B.cardBal=B.cardBal+(bal-B.cardBal)*math.min(1,dt*6);if math.abs(bal-B.cardBal)<.5 then B.cardBal=bal end
 Skin.Rounded(ui,r.x+4,r.y+6,r.w,r.h,16,{0,0,0},.45)
 local bands={{.03,.20,.15},{.04,.24,.17},{.05,.28,.19},{.06,.24,.17}}
 for i,c in ipairs(bands) do local by=r.y+(i-1)*r.h/4;Skin.Rounded(ui,r.x,by,r.w,r.h/4+(i<4 and 8 or 0),i==1 and 16 or 6,c,1) end
 Skin.Rounded(ui,r.x,r.y+r.h-20,r.w,20,16,{.04,.20,.14},1)
 ui:drawRectBorder(r.x,r.y,r.w,r.h,.7,gold[1],gold[2],gold[3])
 if PDA.Animated() then local k=B.Mod(t,4)/4;local sx=r.x+k*(r.w+120)-60;if sx>r.x and sx<r.x+r.w-30 then ui:drawRect(sx,r.y+4,22,r.h-8,.06,1,1,1) end end
 glyph(ui,'Bank',r.x+16,r.y+14,lh()+8,gold);line(ui,T('BankTitle','SURVIVOR.NET BANK'),r.x+lh()+30,r.y+16,r.w*.6,gold)
 Skin.Rounded(ui,r.x+18,r.y+lh()+34,40,30,6,{.88,.72,.32},1);for q=0,2 do ui:drawRect(r.x+20,r.y+lh()+40+q*8,36,1,.6,.5,.35,.1) end
 local no=acctNo();local masked=no:sub(1,3)..'**** '..no:sub(-4)
 line(ui,masked,r.x+70,r.y+lh()+40,r.w-90,P.text,UIFont.Medium)
 line(ui,T('BankBalance','BALANCE'),r.x+18,r.y+r.h-lh(UIFont.Large)-lh()-22,r.w*.5,P.muted)
 line(ui,money(B.cardBal),r.x+18,r.y+r.h-lh(UIFont.Large)-16,r.w*.62,gold,UIFont.Large)
 right(ui,holder():upper(),r.x+r.w-16,r.y+r.h-lh()-14,r.w*.36,P.text)
end
local function padValue() local p=B.pad;return p and tonumber(p.s) or 0 end
local function padKey(k)
 local p=B.pad;if not p then return end
 if k=='C' then p.s='' elseif k=='<' then p.s=p.s:sub(1,-2)
 elseif #p.s<9 then if not (p.s=='' and (k=='0' or k=='00')) then p.s=p.s..k end end
end
local function keypad(ui,r,mx,my,t)
 local s=B.state;local p=B.pad;local dep=p.mode=='dep';local col=dep and green or amber
 local fee=tonumber(s.fee) or 0;local bal=tonumber(s.bal) or 0;local cash=B.Carried()
 local maxA=dep and cash or math.floor(bal/(1+fee))
 PDA.Panel(ui,r.x,r.y,r.w,r.h,P.edge)
 local x0=r.x+16;local w0=r.w-32;local y=r.y+12
 glyph(ui,dep and 'Coin' or 'Bank',x0,y,lh()+6,col)
 line(ui,dep and T('BankPadDep','DEPOSIT TO YOUR ACCOUNT') or T('BankPadWd','WITHDRAW TO YOUR POCKET'),x0+lh()+14,y+2,w0-lh()-60,col,UIFont.Medium)
 button(ui,{x=r.x+r.w-46,y=y-2,w=34,h=30},'X',function() B.pad=nil end,red,false,false,mx,my)
 y=y+lh(UIFont.Medium)+12
 -- from -> to
 local fw=math.floor((w0-40)/2)
 for i=1,2 do
  local isPocket=(dep and i==1) or (not dep and i==2);local bx=x0+(i-1)*(fw+40)
  Skin.Rounded(ui,bx,y,fw,lh()*2+14,6,P.row,.8)
  glyph(ui,isPocket and 'Weight' or 'Bank',bx+8,y+(lh()*2+14-lh()-6)/2,lh()+6,isPocket and P.accent or gold)
  line(ui,isPocket and T('BankPocket','Your pocket') or T('BankYourAccount','Your account'),bx+lh()+20,y+5,fw-lh()-26,P.muted)
  line(ui,money(isPocket and cash or bal),bx+lh()+20,y+7+lh(),fw-lh()-26,isPocket and P.text or gold)
 end
 local ax=x0+fw+8;local ay=y+lh()+3
 for q=0,2 do ui:drawRect(ax+q*8,ay,6,6,PDA.Animated() and (B.Mod(math.floor(t*4)+q,3)==0 and 1 or .35) or .8,col[1],col[2],col[3]) end
 y=y+lh()*2+26
 -- the amount
 local ar={x=x0,y=y,w=w0,h=lh(UIFont.Large)+24}
 Skin.Rounded(ui,ar.x,ar.y,ar.w,ar.h,8,{.004,.012,.008},1);ui:drawRectBorder(ar.x,ar.y,ar.w,ar.h,.8,col[1],col[2],col[3])
 local caret=(PDA.Animated() and B.Mod(math.floor(t*2),2)==0) and '|' or ' '
 right(ui,money(padValue())..caret,ar.x+ar.w-14,ar.y+12,ar.w-28,col,UIFont.Large)
 line(ui,T('BankAmount','Amount'),ar.x+12,ar.y+(ar.h-lh())/2,ar.w*.3,P.muted)
 y=ar.y+ar.h+10
 -- quick amounts
 local qs={{'25%',.25},{'50%',.5},{'75%',.75},{T('BankAll','ALL'),1}};local qw=math.floor((w0-3*8)/4);local qh=math.max(30,lh()+12)
 for i,q in ipairs(qs) do button(ui,{x=x0+(i-1)*(qw+8),y=y,w=qw,h=qh},q[1],function() B.pad.s=tostring(math.floor(maxA*q[2])) end,col,maxA<=0,false,mx,my) end
 y=y+qh+10
 -- the keypad
 local keys={'1','2','3','4','5','6','7','8','9','C','0','<'};local kh=clamp(math.floor((r.y+r.h-y-lh()*2-90)/4)-6,30,56);local kw=math.floor((w0-2*8)/3)
 for i,k in ipairs(keys) do
  local col2=k=='C' and red or k=='<' and amber or P.text;local kr={x=x0+((i-1)-math.floor((i-1)/3)*3)*(kw+8),y=y+math.floor((i-1)/3)*(kh+6),w=kw,h=kh}
  local hov=inside(mx,my,kr)
  Skin.Rounded(ui,kr.x,kr.y,kr.w,kr.h,8,hov and P.buttonHover or P.button,1);ui:drawRectBorder(kr.x,kr.y,kr.w,kr.h,hov and .8 or .35,col[1],col[2],col[3])
  centre(ui,k=='<' and T('BankBack1','DEL') or k,kr.x+kr.w/2,kr.y+(kr.h-lh(UIFont.Medium))/2,kr.w-10,col2,UIFont.Medium)
  hit(ui,kr,function() padKey(k) end)
 end
 y=y+4*(kh+6)+4
 -- what it does
 local a=padValue();local feeA=math.ceil(a*fee)
 local got=dep and (a-feeA) or a;local after=dep and (bal+a-feeA) or (bal-a-feeA)
 line(ui,F('BankFeeLine','Fee %s: %s',(pctText(fee):gsub('^%+','')),money(feeA)),x0,y,w0*.5,P.muted)
 right(ui,F('BankAfter','New balance: %s',money(math.max(0,after))),x0+w0,y,w0*.5,after>=0 and gold or red)
 y=y+lh()+8
 local ok=a>0 and (dep and a<=cash and feeA<a or (not dep and a+feeA<=bal))
 local cr={x=x0,y=y,w=w0,h=math.max(44,r.y+r.h-y-12)}
 local hov=inside(mx,my,cr) and ok
 Skin.Rounded(ui,cr.x,cr.y,cr.w,cr.h,10,ok and (hov and {col[1]*.7,col[2]*.7,col[3]*.7} or {col[1]*.5,col[2]*.5,col[3]*.5}) or P.screen,1)
 ui:drawRectBorder(cr.x,cr.y,cr.w,cr.h,ok and 1 or .3,col[1],col[2],col[3])
 local lab=ok and (dep and F('BankConfirmDep','CONFIRM DEPOSIT  %s',money(a)) or F('BankConfirmWd','CONFIRM WITHDRAWAL  %s',money(got))) or T('BankEnterAmount','Enter an amount')
 centre(ui,lab,cr.x+cr.w/2,cr.y+(cr.h-lh(UIFont.Medium))/2,cr.w-20,ok and P.text or P.muted,UIFont.Medium)
 if ok then hit(ui,cr,function() B.Ask(dep and 'Deposit' or 'Withdraw',{amount=a});B.pad=nil end) end
end
local DAYKEY=function(h) local d=math.floor(((TC.Hours and TC.Hours() or 0)-(tonumber(h) or 0))/24);if d<=0 then return T('BankToday','TODAY') elseif d==1 then return T('BankYesterday','YESTERDAY') end;return F('BankAgoD','%s d ago',d) end
local KINDCOL={lbuy=red,lsell=green,dep=green,wd=amber,int=green,buy=red,sell=green,box=gold,gift=gold,bet=red,win=gold,wheel=gold,bj=gold,forge=amber,stop=red,take=green,open=gold,pay=amber,tin=green,tout=amber}
local function feed(ui,r,mx,my)
 local s=B.state;PDA.Panel(ui,r.x,r.y,r.w,r.h,P.edge)
 glyph(ui,'Timer',r.x+12,r.y+10,lh()+4,P.accent);line(ui,T('BankActivity','ACTIVITY'),r.x+18+lh(),r.y+12,r.w-40,P.accent)
 local logs=s.log or {};local y=r.y+24+lh()
 if #logs==0 then centre(ui,T('BankNoHistory','No movements yet.'),r.x+r.w/2,y+40,r.w-40,P.muted);return end
 local rows={};local last=nil
 for _,e in ipairs(logs) do local dk=DAYKEY(e.h);if dk~=last then rows[#rows+1]={head=dk};last=dk end;rows[#rows+1]=e end
 local H=require 'PRPGE_PDAHome';local rh=math.max(30,lh()*2+10)
 for _,e in ipairs(H.ListView(ui,'bankFeed',rows,r,y,rh+4,r.y+r.h-8)) do
  if e.head then line(ui,e.head,r.x+14,y+rh-lh()-2,r.w-28,P.muted)
  else
   local c=KINDCOL[e.k] or P.accent;local pos=(tonumber(e.a) or 0)>=0;local ic=rh-8
   Skin.Rounded(ui,r.x+12,y+4,ic,ic,ic/2,{c[1]*.25,c[2]*.25,c[3]*.25},1);ui:drawRectBorder(r.x+12,y+4,ic,ic,.6,c[1],c[2],c[3])
   glyph(ui,LOGICON[e.k] or 'Coin',r.x+12+ic*.2,y+4+ic*.2,ic*.6,c)
   local tx=r.x+ic+22;local tw=r.w-ic-34
   line(ui,logText(e),tx,y+4,tw*.64,P.text);line(ui,ago(e.h),tx,y+6+lh(),tw*.64,P.muted)
   right(ui,(pos and '+' or '')..money(e.a),r.x+r.w-16,y+(rh-lh())/2+2,tw*.34,pos and green or red)
  end
  y=y+rh+4
 end
end
local function account(ui,area,mx,my,t,dt)
 local s=B.state;local gap=12
 local lw=math.floor(area.w*.44);local left={x=area.x,y=area.y,w=lw,h=area.h};local rgt={x=area.x+lw+gap,y=area.y,w=area.w-lw-gap,h=area.h}
 local chh=clamp(math.floor(left.h*.42),170,250);card(ui,{x=left.x+4,y=left.y+4,w=left.w-12,h=chh},t,dt)
 -- the two actions
 local y=left.y+chh+20;local tw=math.floor((left.w-12)/2)-4;local th=clamp(math.floor(left.h*.20),70,120)
 for i,m in ipairs({{'dep',T('BankDeposit','DEPOSIT'),'Coin',green,T('BankDepSub','Pocket > account')},{'wd',T('BankWithdraw','WITHDRAW'),'Bank',amber,T('BankWdSub','Account > pocket')}}) do
  local tr={x=left.x+4+(i-1)*(tw+8),y=y,w=tw,h=th};local on=B.pad and B.pad.mode==m[1];local hov=inside(mx,my,tr)
  Skin.Rounded(ui,tr.x,tr.y,tr.w,tr.h,12,on and {m[4][1]*.35,m[4][2]*.35,m[4][3]*.35} or hov and {m[4][1]*.22,m[4][2]*.22,m[4][3]*.22} or P.row,1)
  ui:drawRectBorder(tr.x,tr.y,tr.w,tr.h,on and 1 or hov and .8 or .45,m[4][1],m[4][2],m[4][3])
  local isz=math.min(th-lh()*2-16,40);glyph(ui,m[3],tr.x+(tr.w-isz)/2,tr.y+8,isz,m[4])
  centre(ui,m[2],tr.x+tr.w/2,tr.y+isz+12,tr.w-12,m[4],UIFont.Medium)
  centre(ui,m[5],tr.x+tr.w/2,tr.y+isz+14+lh(UIFont.Medium),tr.w-12,P.muted)
  hit(ui,tr,function() if B.pad and B.pad.mode==m[1] then B.pad=nil else B.pad={mode=m[1],s=''} end end)
 end
 y=y+th+14
 -- what you own
 local inShares=0;for _,c in ipairs(s.co or {}) do inShares=inShares+math.floor((c.own or 0)*(c.p or 0)) end
 local stats={{T('BankInShares','In shares'),money(inShares),P.accent},{T('BankNetWorth','Net worth'),money((tonumber(s.bal) or 0)+inShares+B.Carried()),green},{T('BankRate','Interest a day'),(pctText(tonumber(s.interest) or 0):gsub('^%+','')),gold}}
 local sw=math.floor((left.w-12-16)/3);local sh=lh()*2+16
 if y+sh<left.y+left.h then
  for i,st in ipairs(stats) do
   local sr={x=left.x+4+(i-1)*(sw+8),y=y,w=sw,h=sh}
   Skin.Rounded(ui,sr.x,sr.y,sr.w,sr.h,8,P.row,.7);line(ui,st[1],sr.x+10,sr.y+5,sr.w-16,P.muted);line(ui,st[2],sr.x+10,sr.y+8+lh(),sr.w-16,st[3])
  end
  y=y+sh+10
 end
 if y+lh()*2<left.y+left.h then para(ui,T('BankAccountHint','Money in the bank is safe: it stays with your name when your survivor dies.'),left.x+8,y,left.w-20,P.muted,UIFont.Small,2) end
 if B.pad then keypad(ui,rgt,mx,my,t) else feed(ui,rgt,mx,my) end
end
----------------------------------------------------------------------------
-- MARKET.
----------------------------------------------------------------------------
local function company(id) for _,c in ipairs(B.state and B.state.co or {}) do if c.id==id then return c end end end
local RISK={{key='BankRisk1',label='LOW',c={.40,.92,.55}},{key='BankRisk2',label='MEDIUM',c={.95,.86,.30}},{key='BankRisk3',label='HIGH',c={1,.60,.22}},{key='BankRisk4',label='EXTREME',c={1,.32,.30}}}
local function riskOf(c) return RISK[math.max(1,math.min(4,tonumber(c and c.risk) or 2))] end
local function badge(ui,x,y,c)
 local r=riskOf(c);local s=T(r.key,r.label);local w=width(s)+14;local h=lh()+4
 Skin.Rounded(ui,x,y,w,h,h/2,{r.c[1]*.22,r.c[2]*.22,r.c[3]*.22},1);ui:drawRectBorder(x,y,w,h,.8,r.c[1],r.c[2],r.c[3])
 line(ui,s,x+7,y+2,w-10,r.c);return w
end
-- the candles of a range: '1D' 24 hourly candles, '1W' 28 candles of 6 hours, '4M' one candle a day (today's live)
-- each {o,h,l,c,ago} (ago: hours or days back); open = the close before it
local function candles(c,range)
 local out={};local hh,hx,hn=c.hh or {},c.hx or {},c.hn or {}
 local function hi(i) return tonumber(hx[i]) or hh[i] end
 local function lo(i) return tonumber(hn[i]) or hh[i] end
 if range=='4M' then
  local dd,dx,dn=c.dd or {},c.ddx or {},c.ddn or {}
  for i=2,#dd do local o,cl=dd[i-1],dd[i];out[#out+1]={o=o,c=cl,h=math.max(o,cl,tonumber(dx[i]) or cl),l=math.min(o,cl,tonumber(dn[i]) or cl),ago=#dd-i+1,day=true} end
  local o=dd[#dd] or c.p;local h,l=math.max(o,c.p),math.min(o,c.p)
  for i=math.max(1,#hh-23),#hh do h=math.max(h,hi(i));l=math.min(l,lo(i)) end
  out[#out+1]={o=o,c=c.p,h=h,l=l,ago=0,day=true};return out
 end
 local per=range=='1D' and 1 or 6;local span=range=='1D' and 24 or 168
 local i=math.max(2,#hh-span+1)
 while i<=#hh do
  local j=math.min(#hh,i+per-1);local o=hh[i-1];local h,l=o,o
  for k=i,j do h=math.max(h,hi(k),hh[k]);l=math.min(l,lo(k),hh[k]) end
  out[#out+1]={o=o,c=hh[j],h=h,l=l,ago=#hh-j};i=j+1
 end
 if #out==0 then out[1]={o=c.p,c=c.p,h=c.p,l=c.p,ago=0} end
 return out
end
-- closing prices only (the small lines in the company list)
local function series(c,range)
 local out={};local h=c.hh or {};local n=range=='1D' and 25 or #h
 for i=math.max(1,#h-n+1),#h do out[#out+1]=h[i] end
 if #out==0 then out[1]=c.p end
 return out
end
local function chart(ui,r,v,col)
 local n=#v;if n<2 then return end
 local lo,hi=v[1],v[1];for i=2,n do lo=math.min(lo,v[i]);hi=math.max(hi,v[i]) end
 local span=math.max(.01,hi-lo);local bw=r.w/n;local prev=nil
 for i=1,n do
  local y=r.y+r.h-2-(v[i]-lo)/span*(r.h-4);local x=r.x+(i-1)*bw;local py=prev or y
  ui:drawRect(x,math.min(y,py)-1,math.max(2,bw),math.abs(y-py)+2,.95,col[1],col[2],col[3]);prev=y
 end
 return lo,hi
end
-- the candle chart: green candles closed higher than they opened, red ones lower; the wick is the period's high and
-- low. The range's HIGH and LOW are marked, the price scale is on the left, the last price runs across, your average
-- price is the dashed gold line, and the chart is tinted green or red by how the whole range went. Hover a candle to
-- read its open, high, low and close.
local function candleChart(ui,r,list,avg,mx,my)
 local n=#list;if n==0 then return end
 local lo,hi=list[1].l,list[1].h;local hiI,loI=1,1
 for i,k in ipairs(list) do if k.h>hi then hi=k.h;hiI=i end;if k.l<lo then lo=k.l;loI=i end end
 -- your average price joins the scale only when it is near the candles (far away it is a tag on the edge)
 local top,bottom=hi,lo;local near=avg and avg<=hi+(hi-lo)*.6+.01 and avg>=lo-(hi-lo)*.6-.01
 if near then top=math.max(top,avg);bottom=math.min(bottom,avg) end
 local pad=math.max(.01,(top-bottom)*.12);top=top+pad;bottom=math.max(0,bottom-pad);local span=math.max(.01,top-bottom)
 local function Y(v) return r.y+r.h-(v-bottom)/span*r.h end
 local up=list[n].c>=list[1].o;local tone=up and green or red
 -- background tinted by the range, the price scale
 Skin.Rounded(ui,r.x-4,r.y-4,r.w+8,r.h+8,5,{.004,.014,.010},1)
 ui:drawRect(r.x,r.y,r.w,r.h,.06,tone[1],tone[2],tone[3]);ui:drawRectBorder(r.x-4,r.y-4,r.w+8,r.h+8,.45,tone[1],tone[2],tone[3])
 for g=0,4 do
  local v=bottom+span*g/4;local y=Y(v)
  ui:drawRect(r.x,y,r.w,1,.13,P.edge[1],P.edge[2],P.edge[3]);right(ui,price(v),r.x-8,y-lh()/2,60,P.muted)
 end
 -- candles
 local cw=r.w/n;local body=math.max(1,math.floor(cw*.66));local hov=nil
 for i,k in ipairs(list) do
  local cx=r.x+(i-.5)*cw;local isUp=k.c>=k.o;local col=isUp and green or red
  local yh,yl,yo,yc=Y(k.h),Y(k.l),Y(k.o),Y(k.c)
  local ww=math.max(1,math.floor(cw*.12))
  ui:drawRect(cx-ww/2,yh,ww,math.max(1,yl-yh),.9,col[1],col[2],col[3])
  local bt=math.min(yo,yc);local bh=math.max(1,math.abs(yc-yo))
  ui:drawRect(cx-body/2,bt,body,bh,.92,col[1],col[2],col[3])
  if body>=6 and bh>=4 and isUp then ui:drawRect(cx-body/2+1,bt+1,body-2,bh-2,.6,.02,.08,.04) end   -- green bodies hollow, red filled
  if mx>=cx-cw/2 and mx<cx+cw/2 and my>=r.y and my<r.y+r.h then hov={k=k,x=cx} end
 end
 -- the range's high and low
 local function mark(i,v,isHigh)
  local cx=r.x+(i-.5)*cw;local y=Y(v);local s=(isHigh and T('BankHigh','HIGH') or T('BankLow','LOW'))..' '..price(v)
  local w=width(s)+10;local bx=clamp(cx-w/2,r.x,r.x+r.w-w);local by=isHigh and (y-lh()-8) or (y+6)
  by=clamp(by,r.y+1,r.y+r.h-lh()-3);local col=isHigh and green or red
  Skin.Rounded(ui,bx,by,w,lh()+2,4,{.02,.05,.035},.92);ui:drawRectBorder(bx,by,w,lh()+2,.7,col[1],col[2],col[3])
  line(ui,s,bx+5,by+1,w-8,col)
 end
 mark(hiI,hi,true);mark(loI,lo,false)
 -- your average price and the last price
 if avg and near then local y=Y(avg);for x=r.x,r.x+r.w-8,14 do ui:drawRect(x,y,8,1,.85,gold[1],gold[2],gold[3]) end
 elseif avg then
  local s=T('BankAvg','Your average')..' '..price(avg)..(avg>hi and '  ^' or '  v');local w=width(s)+12
  local by=avg>hi and r.y+2 or r.y+r.h-lh()-4
  Skin.Rounded(ui,r.x+r.w-w-4,by,w,lh()+2,4,{.08,.06,.01},.9);ui:drawRectBorder(r.x+r.w-w-4,by,w,lh()+2,.8,gold[1],gold[2],gold[3])
  line(ui,s,r.x+r.w-w+2,by+1,w-8,gold)
 end
 local last=list[n].c;local ly=Y(last)
 for x=r.x,r.x+r.w-6,10 do ui:drawRect(x,ly,5,1,.7,tone[1],tone[2],tone[3]) end
 local tag=price(last);local tw=width(tag)+10
 Skin.Rounded(ui,r.x+r.w+6,ly-lh()/2-1,tw,lh()+2,4,tone,1);line(ui,tag,r.x+r.w+11,ly-lh()/2,tw-8,{.02,.05,.03})
 -- the candle under the mouse
 if hov then
  local k=hov.k;ui:drawRect(hov.x,r.y,1,r.h,.35,1,1,1)
  local when=k.ago==0 and T('BankNow','now') or (k.day and F('BankAgoD','%s d ago',k.ago) or F('BankAgoH','%s h ago',k.ago))
  local rows={when,'O '..price(k.o),'H '..price(k.h),'L '..price(k.l),'C '..price(k.c)..'  '..pctText(k.o>0 and (k.c-k.o)/k.o or 0)}
  local bw2=0;for _,s in ipairs(rows) do bw2=math.max(bw2,width(s)) end;bw2=bw2+16
  local bh2=#rows*(lh()+2)+8;local bx=hov.x+12;if bx+bw2>r.x+r.w then bx=hov.x-12-bw2 end
  Skin.Rounded(ui,bx,r.y+6,bw2,bh2,5,{.01,.03,.02},.95);ui:drawRectBorder(bx,r.y+6,bw2,bh2,.6,P.edge[1],P.edge[2],P.edge[3])
  for i,s in ipairs(rows) do line(ui,s,bx+8,r.y+10+(i-1)*(lh()+2),bw2-12,i==1 and P.muted or (k.c>=k.o and green or red)) end
 end
 return lo,hi,up
end
-- what the week says about the company (the server never tells the hidden mood)
local function moodOf(c)
 local w=tonumber(c.ch7) or 0;local d=tonumber(c.ch24) or 0
 if w<=-.20 or d<=-.12 then return T('BankMoodCrash','Crashing'),red end
 if w>=.20 then return T('BankMoodRally','Rallying'),green end
 if w<=-.05 then return T('BankTrendDown','Falling'),red end
 if w>=.05 then return T('BankTrendUp','Rising'),green end
 return T('BankTrendFlat','Steady'),P.muted
end
B.range='1W';B.stopPick=0;B.takePick=0
local STOPS={0,5,10,15,20,30,50};local TAKES={0,10,20,30,50,100,200}
local function idx(list,v) for i,x in ipairs(list) do if x==v then return i end end;return 1 end
local function market(ui,area,mx,my)
 local s=B.state;local gap=12
 local lw=math.floor(area.w*.40);local left={x=area.x,y=area.y,w=lw,h=area.h};local rgt={x=area.x+lw+gap,y=area.y,w=area.w-lw-gap,h=area.h}
 PDA.Panel(ui,left.x,left.y,left.w,left.h,P.edge);PDA.Panel(ui,rgt.x,rgt.y,rgt.w,rgt.h,P.edge)
 glyph(ui,'Chart',left.x+12,left.y+10,lh()+4,P.accent);line(ui,T('BankMarket','TRADER COMPANIES'),left.x+18+lh(),left.y+12,left.w-40,P.accent)
 local y=left.y+22+lh();local n=#BD.CO_ORDER
 local rh=clamp(math.floor((left.y+left.h-8-y)/n)-4,lh()*2+8,72)
 local Tr=PRPGE_PDATraders
 for _,id in ipairs(BD.CO_ORDER) do
  local c=company(id);local rr={x=left.x+8,y=y,w=left.w-16,h=rh}
  local sel=B.sel==id;local hov=inside(mx,my,rr)
  ui:drawRect(rr.x,rr.y,rr.w,rr.h,sel and .9 or hov and .7 or .45,sel and P.buttonHover[1] or P.row[1],sel and P.buttonHover[2] or P.row[2],sel and P.buttonHover[3] or P.row[3])
  if sel then ui:drawRect(rr.x,rr.y,3,rr.h,1,gold[1],gold[2],gold[3]) end
  local isz=rh-8;if Tr and Tr.TraderIcon then Tr.TraderIcon(ui,id,rr.x+5,rr.y+4,isz,1) end
  local tx=rr.x+isz+12;local sw=math.min(84,math.floor(rr.w*.20));local tw=rr.w-isz-20-sw
  line(ui,TC.Business(id),tx,rr.y+4,tw,P.text)
  if c then
   local ch=tonumber(c.ch24) or 0
   line(ui,price(c.p),tx,rr.y+6+lh(),tw*.36,gold)
   line(ui,pctText(ch),tx+tw*.37,rr.y+6+lh(),tw*.27,ch>=0 and green or red)
   local r1=riskOf(c);ui:drawRect(rr.x+rr.w-sw-14,rr.y+6,4,rr.h-12,1,r1.c[1],r1.c[2],r1.c[3])
   chart(ui,{x=rr.x+rr.w-sw-6,y=rr.y+6,w=sw,h=rh-12},series(c,'1W'),(tonumber(c.ch7) or 0)>=0 and green or red)
   if (c.own or 0)>0 then glyph(ui,'Pin',tx+tw-16,rr.y+5,14,gold) end
  end
  hit(ui,rr,function() if B.sel~=id then B.sel=id;B.stopPick=0;B.takePick=0 end end)
  y=y+rh+4
 end
 -- the chosen company
 local c=company(B.sel);local x0=rgt.x+14;local w0=rgt.w-28
 local isz=lh(UIFont.Medium)*2+6;if Tr and Tr.TraderIcon then Tr.TraderIcon(ui,B.sel,x0,rgt.y+12,isz,1) end
 local nx=x0+isz+10
 line(ui,TC.Business(B.sel),nx,rgt.y+10,w0*.55-isz,P.text,UIFont.Medium)
 if not c then return end
 local bw=badge(ui,nx,rgt.y+16+lh(UIFont.Medium),c)
 local ms,mc=moodOf(c);line(ui,ms,nx+bw+10,rgt.y+18+lh(UIFont.Medium),w0*.3,mc)
 right(ui,price(c.p),rgt.x+rgt.w-14,rgt.y+8,w0*.35,gold,UIFont.Large)
 local d1,d7=tonumber(c.ch24) or 0,tonumber(c.ch7) or 0
 right(ui,T('BankChange24','24 h')..' '..pctText(d1)..'   '..T('BankChange7','7 days')..' '..pctText(d7),rgt.x+rgt.w-14,rgt.y+12+lh(UIFont.Large),w0*.45,d7>=0 and green or red)
 -- the range keys and the chart
 local ky=rgt.y+isz+22;local kw=56
 for i,rg in ipairs({'1D','1W','4M'}) do button(ui,{x=x0+(i-1)*(kw+6),y=ky,w=kw,h=lh()+10},T('BankRange'..rg,rg),function() B.range=rg end,gold,false,B.range==rg,mx,my) end
 local own=c.own or 0;local avg=own>0 and (c.cost or 0)/own or nil
 local cl=candles(c,B.range);local ch=cl[1].o>0 and (cl[#cl].c-cl[1].o)/cl[1].o or 0
 local rlo,rhi=cl[1].l,cl[1].h;for _,k in ipairs(cl) do rlo=math.min(rlo,k.l);rhi=math.max(rhi,k.h) end
 right(ui,T('BankHigh','HIGH')..' '..price(rhi)..'   '..T('BankLow','LOW')..' '..price(rlo)..'   '..pctText(ch),x0+w0,ky+5,w0-3*62-10,ch>=0 and green or red)
 local cy=ky+lh()+18;local tagW=width(price(c.p))+20
 local cr={x=x0+64,y=cy,w=w0-64-tagW,h=clamp(math.floor(rgt.h*.30),90,260)}
 candleChart(ui,cr,cl,avg,mx,my)
 local y2=cr.y+cr.h+12
 -- your position
 local value=math.floor(own*c.p);local profit=value-(c.cost or 0)
 line(ui,F('BankOwned','Your shares: %s',commas(own))..(avg and ('  @ '..price(avg)) or ''),x0,y2,w0*.45,P.text)
 line(ui,F('BankValue','Value: %s',money(value)),x0+w0*.46,y2,w0*.25,gold)
 if own>0 then right(ui,F('BankProfit','Profit: %s',(profit>=0 and '+' or '')..money(profit)),x0+w0,y2,w0*.28,profit>=0 and green or red) end
 y2=y2+lh()+10
 -- how many shares, buy and sell
 local fee=tonumber(s.fee) or 0;local bal=tonumber(s.bal) or 0
 local maxBuy=math.floor(bal/(c.p*(1+fee)))
 line(ui,T('BankQty','Shares'),x0,y2+6,90,P.muted)
 local qs={1,10,100};local qw=math.floor((w0-96-3*8)/4);local qh=math.max(28,lh()+10)
 for i,q in ipairs(qs) do button(ui,{x=x0+96+(i-1)*(qw+8),y=y2,w=qw,h=qh},tostring(q),function() B.qty=q end,gold,false,B.qty==q,mx,my) end
 button(ui,{x=x0+96+3*(qw+8),y=y2,w=qw,h=qh},T('BankMax','MAX'),function() B.qty='max' end,gold,false,B.qty=='max',mx,my)
 y2=y2+qh+8
 local nb=B.qty=='max' and maxBuy or B.qty;local ns=B.qty=='max' and own or math.min(B.qty,own)
 local cost=math.ceil(c.p*nb*(1+fee));local gets=math.floor(c.p*ns*(1-fee))
 local kw2=math.floor((w0-10)/2);local kh=math.max(40,lh()*2+12)
 local br={x=x0,y=y2,w=kw2,h=kh};local sr={x=x0+kw2+10,y=y2,w=kw2,h=kh}
 local canB=nb>0 and cost<=bal;local canS=ns>0
 key(ui,br,'',false,inside(mx,my,br),green,not canB);key(ui,sr,'',false,inside(mx,my,sr),red,not canS)
 centre(ui,T('BankBuy','BUY')..' '..commas(nb),br.x+kw2/2,br.y+5,kw2-12,canB and green or P.muted)
 centre(ui,F('BankCost','Cost %s',money(cost)),br.x+kw2/2,br.y+7+lh(),kw2-12,P.muted)
 centre(ui,T('BankSell','SELL')..' '..commas(ns),sr.x+kw2/2,sr.y+5,kw2-12,canS and red or P.muted)
 centre(ui,F('BankGets','You get %s',money(gets)),sr.x+kw2/2,sr.y+7+lh(),kw2-12,P.muted)
 if canB then hit(ui,br,function() B.Ask('Buy',{co=B.sel,n=nb}) end) end
 if canS then hit(ui,sr,function() B.Ask('Sell',{co=B.sel,n=ns}) end) end
 y2=y2+kh+10
 -- stop loss and take profit (the server sells everything when one is hit and sends you a mail)
 if own>0 and y2+qh*2<rgt.y+rgt.h then
  local o=c.o
  local okey=o and (tostring(o.sp)..'/'..tostring(o.tp)) or '-'
  if B.ordFor~=B.sel or B.ordSeen~=okey then B.ordFor=B.sel;B.ordSeen=okey;B.stopPick=o and o.sp or 0;B.takePick=o and o.tp or 0 end
  local half=math.floor((w0-10)/2)
  for k=1,2 do
   local list=k==1 and STOPS or TAKES;local cur=k==1 and B.stopPick or B.takePick;local col=k==1 and red or green
   local rx=x0+(k-1)*(half+10)
   line(ui,k==1 and T('BankStopLoss','Stop loss') or T('BankTakeProfit','Take profit'),rx,y2,half*.5,col)
   local at=cur>0 and price(c.p*(1+(k==1 and -cur or cur)/100)) or T('BankOff','Off')
   right(ui,at,rx+half,y2,half*.5,cur>0 and P.text or P.muted)
   local sr2={x=rx,y=y2+lh()+4,w=half,h=qh};local b2=qh
   button(ui,{x=sr2.x,y=sr2.y,w=b2,h=qh},'-',function() local i=idx(list,cur);if k==1 then B.stopPick=list[math.max(1,i-1)] else B.takePick=list[math.max(1,i-1)] end end,col,false,false,mx,my)
   Skin.Rounded(ui,sr2.x+b2+4,sr2.y,half-2*b2-8,qh,5,{.015,.04,.03},1)
   centre(ui,cur>0 and ((k==1 and '-' or '+')..cur..'%') or T('BankOff','Off'),sr2.x+half/2,sr2.y+(qh-lh())/2,half-2*b2-12,cur>0 and col or P.muted)
   button(ui,{x=sr2.x+half-b2,y=sr2.y,w=b2,h=qh},'+',function() local i=idx(list,cur);if k==1 then B.stopPick=list[math.min(#list,i+1)] else B.takePick=list[math.min(#list,i+1)] end end,col,false,false,mx,my)
  end
  y2=y2+lh()+qh+10
  local changed=not o and (B.stopPick>0 or B.takePick>0) or (o and ((o.sp or 0)~=B.stopPick or (o.tp or 0)~=B.takePick))
  local lab=(o and B.stopPick==0 and B.takePick==0) and T('BankOrdersClear','REMOVE ORDERS') or T('BankOrdersSet','SET ORDERS')
  button(ui,{x=x0,y=y2,w=w0,h=qh},lab,function() B.Ask('Orders',{co=B.sel,stop=B.stopPick,take=B.takePick}) end,amber,not changed,false,mx,my)
  if o and (o.stop or o.take) then
   -- the orders in force: each one a chip with its own X (one click removes it; the other keeps its price)
   y2=y2+qh+4
   local lab=T('BankOrdersActive','Active')..':';line(ui,lab,x0,y2+4,w0*.2,amber)
   local cx=x0+width(lab)+10;local chH=lh()+8
   for _,k in ipairs({'stop','take'}) do
    local v=o[k]
    if v then
     local col=k=='stop' and red or green
     local s=(k=='stop' and T('BankStopLoss','Stop loss') or T('BankTakeProfit','Take profit'))..' '..price(v)
     local cw=width(s)+16+chH;local cr={x=cx,y=y2,w=cw,h=chH};local xr={x=cx+cw-chH,y=y2,w=chH,h=chH}
     local hov=inside(mx,my,xr)
     Skin.Rounded(ui,cr.x,cr.y,cr.w,cr.h,chH/2,{col[1]*.18,col[2]*.18,col[3]*.18},1);ui:drawRectBorder(cr.x,cr.y,cr.w,cr.h,.8,col[1],col[2],col[3])
     line(ui,s,cr.x+10,cr.y+4,cw-chH-14,col)
     Skin.Rounded(ui,xr.x+3,xr.y+3,xr.w-6,xr.h-6,(xr.h-6)/2,hov and col or {col[1]*.4,col[2]*.4,col[3]*.4},1)
     centre(ui,'X',xr.x+xr.w/2,xr.y+4,xr.w-6,hov and {0,0,0} or {1,1,1})
     hit(ui,xr,function() B.Ask('Orders',{co=B.sel,clear=k});if k=='stop' then B.stopPick=0 else B.takePick=0 end end)
     cx=cx+cw+10
    end
   end
  end
  y2=y2+qh+8
 end
 -- news
 if y2+lh()*2<rgt.y+rgt.h then
  ui:drawRect(x0,y2,w0,1,.5,P.edge[1],P.edge[2],P.edge[3]);y2=y2+6
  line(ui,T('BankNews','NEWS'),x0,y2,w0,P.accent);y2=y2+lh()+4
  local news=s.news or {}
  if #news==0 then line(ui,T('BankNoNews','Quiet markets.'),x0,y2,w0,P.muted) end
  for _,e in ipairs(news) do
   if y2+lh()>rgt.y+rgt.h-6 then break end
   local k=tonumber(e.k) or 1
   local nk=k==4 and 'BankNewsCrash' or k==5 and (e.up and 'BankNewsBull' or 'BankNewsBear') or ((e.up and 'BankNewsUp' or 'BankNewsDown')..tostring(math.max(1,math.min(3,k))))
   local txt=F(nk,'%s: %s',TC.Business(tostring(e.co)),tostring(e.pct)..'%')
   line(ui,ago(e.h)..'  '..txt,x0,y2,w0,e.up and green or red);y2=y2+lh()+3
  end
 end
end
----------------------------------------------------------------------------
-- MYSTERY BOXES: every box of the mod (Normal / Rare / Legendary at their bank prices, then the custom ones), big
-- cards; a box chosen opens the purchase panel: DELIVER (to the inventory), OPEN NOW (rolled at once with the box
-- reveal, like the skill tree's) or GIFT (to a survivor online, by mail, with a message). Paid from the account.
----------------------------------------------------------------------------
local TIERCOL={Normal={.62,.90,.70},Rare={.40,.66,1},Legendary={1,.78,.28},Custom={.78,.50,1}}
local TIERNAME={Normal={'BankBoxNameNormal','Mystery Box'},Rare={'BankBoxNameRare','Rare Mystery Box'},Legendary={'BankBoxNameLegendary','Legendary Mystery Box'}}
local function boxName(b) if b.name and b.name~='' then return b.name end;local n=TIERNAME[b.tier];if n then return T(n[1],n[2]) end;return TC.ItemName(b.item) end
B.BoxName=boxName
local function boxBlurb(b)
 if b.tier=='Rare' then return T('BankBoxRareSub','Better chances of rare rewards') end
 if b.tier=='Legendary' then return T('BankBoxLegSub','The best chances of legendary rewards') end
 if b.tier=='Custom' then return F('BankBoxRewards','%s rewards',tostring(b.n or 0)) end
 return T('BankBoxNormalSub','The original Mystery Box')
end
-- the box picture alive: glow rings, a slow bob, sparkles
local glow=function(...) return B.Glow(...) end
local function boxArt(ui,b,cx,cy,size,t,hot)
 local c=TIERCOL[b.tier] or TIERCOL.Custom;local anim=PDA.Animated()
 local k=anim and (.5+.5*math.sin(t*2.2+(cx*.01))) or .6
 glow(ui,cx,cy,size*(.85+(hot and .08 or 0)+k*.06),c,.55+.25*k);glow(ui,cx,cy,size*.45,{1,1,1},.10+.08*k)
 if anim then
  for q=0,5 do local a=t*.8+q*1.047;local rr=size*.62;local sx=cx+math.cos(a)*rr;local sy=cy+math.sin(a)*rr*.55
   local s=3+2*math.sin(t*3+q);ui:drawRect(sx-s/2,sy-s/2,s,s,.8,c[1],c[2],c[3]) end
 end
 local bob=anim and math.sin(t*2.6+cx*.02)*size*.04 or 0;local isz=math.floor(size*.72)
 local tex=TC.ItemIcon(b.item)
 if tex then ui:drawTextureScaled(tex,cx-isz/2,cy-isz/2+bob,isz,isz,1,1,1,1) else glyph(ui,'Parcel',cx-isz/2,cy-isz/2+bob,isz,c) end
 -- a custom box shows the first item of its reward list on a badge in front of the box
 local rt=b.icon and TC.ItemIcon(b.icon)
 if rt then
  local bs=math.floor(isz*.62);local bx=cx+isz*.12;local by=cy+isz*.02+bob
  B.Glow(ui,bx+bs/2,by+bs/2,bs*.9,c,.6)
  Skin.Rounded(ui,bx,by,bs,bs,bs/2-2,{.06,.04,.08},1);ui:drawRectBorder(bx,by,bs,bs,.9,c[1],c[2],c[3])
  TC.DrawIcon(ui,rt,bx+bs*.14,by+bs*.14,bs*.72)
 end
end
B.shop={sel=nil,mode=nil,step=nil,to=nil,page=1}
B.players=nil;B.anim=nil
function B.OpenNow(info)
 local p=player();if not p then return end
 local okR=pcall(require,'RPG_Client_RandomboxRevealUI')
 -- 1.0.9: the reveal of the box bought (a Rare or Legendary one showed the Normal reveal; the roll was right)
 local tier=({['RPGSkillTree.Randombox_Rare']='Rare',['RPGSkillTree.Randombox_Legendary']='Legendary'})[info.item] or 'Normal'
 local RUI=RPG_RandomboxRevealUI;local id=(RUI and RUI.BeginRequest and RUI.BeginRequest(tier,1)) or ''
 -- 1.0.11: the reveal of a bank box offers OPEN ANOTHER (client/PRPGE_BankBoxAgain.lua); a reveal asking for the next one waits for this id
 if RUI then
  local lb=(not info.back) and B.lastBuy or {};RUI.bankOpen={rid=id,buy=lb.id,price=lb.price,back=info.back}
  local w=RUI.instance;if w and w._bank and w._bankAsk then w.requestId=id;w._bankAsk=nil end
  pcall(require,'PRPGE_BankBoxAgain')
 end
 local args={boxType=info.item,boxId=info.box or 'default',tier=tier,count=1,requestId=id}
 local okG,Gd=pcall(require,'PRPGE_RevealGuard');if okG and type(Gd)=='table' and Gd.Asked then Gd.Asked(id) end   -- 1.0.12: watched until its reveal shows
 if single() then if RPG_SP_OpenRandombox then local okO,errO=pcall(RPG_SP_OpenRandombox,p,args);if not okO then print('[PRPGE Bank] OPEN NOW: '..tostring(errO)) end end   -- 1.0.12: the error is reported
 elseif sendClientCommand then sendClientCommand(p,'RPGSkillTree','RandomboxOpen',args) end
end
-- the grid of boxes: the number of columns and rows that gives the biggest cards for EVERY box on one screen (any
-- number of boxes); big cards tall, small ones compact (picture on the left); only when even compact cards would be
-- too small does the list scroll (mouse wheel)
local function shopLayout(n,W,H,g)
 local best=nil
 for c=1,math.min(n,10) do
  local rows=math.ceil(n/c);local cw=math.floor((W-(c-1)*g)/c);local ch=math.floor((H-(rows-1)*g)/rows)
  if cw>=150 then
   local tall=math.min(ch,math.floor(cw*1.55));local score=cw*math.min(tall,cw*1.55)
   -- a short card lays its picture on the left: it needs width; a tall one stacks: it needs height
   local ok=tall>=200 or (tall>=70 and cw>=250)
   if ok and (not best or score>best.score) then best={c=c,rows=rows,cw=cw,ch=tall,score=score} end
  end
 end
 if best then return best end
 local c=math.max(1,math.min(n,math.floor((W+g)/(260+g))));return {c=c,rows=math.ceil(n/c),cw=math.floor((W-(c-1)*g)/c),ch=78,scroll=true}
end
B.ShopLayout=shopLayout
local function bigCard(ui,r,b,t,hov,can)
 local c=TIERCOL[b.tier] or TIERCOL.Custom
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,12,{c[1]*.10,c[2]*.10,c[3]*.10},1)
 local bandH=math.max(lh()+10,math.floor(r.h*.10))
 Skin.Rounded(ui,r.x,r.y,r.w,bandH,12,{c[1]*.25,c[2]*.25,c[3]*.25},1)
 for e=0,(hov and 2 or 0) do ui:drawRectBorder(r.x-e,r.y-e,r.w+2*e,r.h+2*e,(hov and .9 or .55)-.25*e,c[1],c[2],c[3]) end
 local tag=b.tier=='Custom' and T('BankTierCustom','SPECIAL') or T('BankTier'..b.tier,b.tier:upper())
 centre(ui,tag,r.x+r.w/2,r.y+(bandH-lh())/2,r.w-12,c)
 local priceH=lh(UIFont.Medium)+14;local textH=lh(UIFont.Medium)+lh()+10
 local artRoom=r.h-bandH-priceH-textH-24;local artS=math.max(40,math.min(r.w*.62,artRoom/1.15))
 boxArt(ui,b,r.x+r.w/2,r.y+bandH+8+artRoom/2,artS,t,hov)
 local ty=r.y+bandH+12+artRoom
 centre(ui,boxName(b),r.x+r.w/2,ty,r.w-16,P.text,UIFont.Medium);centre(ui,boxBlurb(b),r.x+r.w/2,ty+lh(UIFont.Medium)+4,r.w-16,P.muted)
 local pr={x=r.x+12,y=r.y+r.h-priceH-10,w=r.w-24,h=priceH}
 Skin.Rounded(ui,pr.x,pr.y,pr.w,pr.h,8,can and {c[1]*.35,c[2]*.35,c[3]*.35} or P.screen,1);ui:drawRectBorder(pr.x,pr.y,pr.w,pr.h,can and .9 or .3,c[1],c[2],c[3])
 centre(ui,money(b.price),pr.x+pr.w/2,pr.y+7,pr.w-12,can and gold or P.muted,UIFont.Medium)
end
local function smallCard(ui,r,b,t,hov,can)
 local c=TIERCOL[b.tier] or TIERCOL.Custom
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,10,{c[1]*.10,c[2]*.10,c[3]*.10},1)
 for e=0,(hov and 1 or 0) do ui:drawRectBorder(r.x-e,r.y-e,r.w+2*e,r.h+2*e,(hov and .9 or .5)-.3*e,c[1],c[2],c[3]) end
 ui:drawRect(r.x,r.y+6,4,r.h-12,1,c[1],c[2],c[3])
 local s=math.min(r.h-8,96);boxArt(ui,b,r.x+10+s/2,r.y+r.h/2,s*.9,t,hov)
 local tx=r.x+s+18;local tw=r.w-s-26;local pw=math.min(tw*.42,width(money(b.price),UIFont.Medium)+24)
 local tag=b.tier=='Custom' and T('BankTierCustom','SPECIAL') or T('BankTier'..b.tier,b.tier:upper())
 local midY=r.y+r.h/2
 line(ui,tag,tx,midY-lh(UIFont.Medium)/2-lh()-2,tw-pw-8,c)
 line(ui,boxName(b),tx,midY-lh(UIFont.Medium)/2,tw-pw-8,P.text,UIFont.Medium)
 if r.h>=lh(UIFont.Medium)+lh()*2+16 then line(ui,boxBlurb(b),tx,midY+lh(UIFont.Medium)/2+2,tw-pw-8,P.muted) end
 local pr={x=r.x+r.w-pw-10,y=midY-(lh(UIFont.Medium)+12)/2,w=pw,h=lh(UIFont.Medium)+12}
 Skin.Rounded(ui,pr.x,pr.y,pr.w,pr.h,8,can and {c[1]*.35,c[2]*.35,c[3]*.35} or P.screen,1);ui:drawRectBorder(pr.x,pr.y,pr.w,pr.h,can and .9 or .3,c[1],c[2],c[3])
 centre(ui,money(b.price),pr.x+pr.w/2,pr.y+6,pr.w-10,can and gold or P.muted,UIFont.Medium)
end
local function shopCards(ui,area,mx,my,t)
 local s=B.state;local list=s.boxes or {}
 PDA.Panel(ui,area.x,area.y,area.w,area.h,P.edge)
 glyph(ui,'Parcel',area.x+12,area.y+10,lh()+4,gold);line(ui,T('BankBoxes','MYSTERY BOX SHOP')..'  ('..#list..')',area.x+18+lh(),area.y+12,area.w*.5,P.accent)
 right(ui,F('BankBoxBal','Paid from your account: %s',money(B.Balance() or 0)),area.x+area.w-14,area.y+12,area.w*.45,gold)
 local y=area.y+26+lh()
 if #list==0 then para(ui,T('BankNoBoxes','No boxes for sale. An admin sets their prices (admin console > Mystery Boxes).'),area.x+16,y,area.w-32,P.muted,UIFont.Small,3);return end
 local g=12;local W=area.w-20;local H=area.y+area.h-y-10
 local L=shopLayout(#list,W,H,g);local bal=tonumber(s.bal) or 0
 local compact=L.scroll or L.ch<200
 local first,offY=1,0
 if L.scroll then
  -- more boxes than fit: whole rows scroll with the mouse wheel
  local vis=math.max(1,math.floor((H+g)/(L.ch+g)));local maxOff=math.max(0,L.rows-vis)
  ui._lists=ui._lists or {};ui._listScroll=ui._listScroll or {}
  local off=clamp(ui._listScroll.bankShop or 0,0,maxOff);ui._listScroll.bankShop=off
  ui._lists.bankShop={x=area.x,y=y,w=area.w,h=H,max=maxOff}
  first=off*L.c+1;offY=0
  if maxOff>0 then local th=math.max(20,H*vis/L.rows);ui:drawRect(area.x+area.w-8,y,3,H,.3,P.row[1],P.row[2],P.row[3]);ui:drawRect(area.x+area.w-8,y+(H-th)*off/maxOff,3,th,.9,gold[1],gold[2],gold[3]) end
 else
  offY=math.floor((H-(L.rows*L.ch+(L.rows-1)*g))/2)
 end
 for i=first,#list do
  local b=list[i];local k=i-first;local col=k-math.floor(k/L.c)*L.c;local row=math.floor(k/L.c)
  local r={x=area.x+10+col*(L.cw+g),y=y+offY+row*(L.ch+g),w=L.cw,h=L.ch}
  if r.y+r.h>area.y+area.h-4 then break end
  local hov=inside(mx,my,r);local can=bal>=(b.price or 0)
  if compact then smallCard(ui,r,b,t,hov,can) else bigCard(ui,r,b,t,hov,can) end
  hit(ui,r,function() B.shop.sel=b.id;B.shop.mode=nil;B.shop.step=nil end)
 end
end
local function selected() for _,b in ipairs(B.state and B.state.boxes or {}) do if b.id==B.shop.sel then return b end end end
local MODES={{'deliver','Weight','BankModeDeliver','DELIVER','BankModeDeliverSub','To your inventory'},{'open','Parcel','BankModeOpen','OPEN NOW','BankModeOpenSub','Rolled right away'},
 {'gift','Mail','BankModeGift','GIFT','BankModeGiftSub','To a survivor online, by mail'}}
-- the purchase panel over the cards
local function purchase(ui,area,mx,my,t)
 local b=selected();if not b then B.shop.sel=nil;return end
 local s=B.state;local bal=tonumber(s.bal) or 0;local can=bal>=b.price;local c=TIERCOL[b.tier] or TIERCOL.Custom
 ui:drawRect(area.x,area.y,area.w,area.h,.72,0,0,0)
 local pw=math.min(area.w-40,920);local ph=math.min(area.h-30,520);local r={x=area.x+(area.w-pw)/2,y=area.y+(area.h-ph)/2,w=pw,h=ph}
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,14,{.01,.03,.02},.98);ui:drawRectBorder(r.x,r.y,r.w,r.h,.9,c[1],c[2],c[3])
 hit(ui,area,function() end,true)   -- the panel takes every click over the page
 button(ui,{x=r.x+r.w-44,y=r.y+10,w=34,h=30},'X',function() B.shop.sel=nil;B.shop.step=nil end,red,false,false,mx,my)
 local aw=math.floor(r.w*.36);boxArt(ui,b,r.x+aw/2+10,r.y+r.h*.42,math.min(aw*.8,r.h*.5),t,true)
 centre(ui,boxName(b),r.x+aw/2+10,r.y+r.h*.42+math.min(aw*.8,r.h*.5)*.75+10,aw-20,P.text,UIFont.Medium)
 centre(ui,boxBlurb(b),r.x+aw/2+10,r.y+r.h*.42+math.min(aw*.8,r.h*.5)*.75+14+lh(UIFont.Medium),aw-20,c)
 local x0=r.x+aw+20;local w0=r.w-aw-40;local y=r.y+18
 if B.shop.step=='gift' then return B.GiftStep(ui,{x=x0,y=y,w=w0,h=r.y+r.h-y-16},b,mx,my,t) end
 line(ui,T('BankHowBuy','HOW DO YOU WANT IT?'),x0,y,w0-50,gold,UIFont.Medium);y=y+lh(UIFont.Medium)+14
 local mh=math.max(56,lh(UIFont.Medium)+lh()+24)
 for _,m in ipairs(MODES) do
  local mr={x=x0,y=y,w=w0,h=mh};local on=B.shop.mode==m[1];local hov=inside(mx,my,mr)
  Skin.Rounded(ui,mr.x,mr.y,mr.w,mr.h,10,on and {c[1]*.28,c[2]*.28,c[3]*.28} or hov and P.button or P.row,1)
  ui:drawRectBorder(mr.x,mr.y,mr.w,mr.h,on and 1 or hov and .7 or .35,c[1],c[2],c[3])
  local isz=mh-20;glyph(ui,m[2],mr.x+12,mr.y+10,isz,on and gold or c)
  line(ui,T(m[3],m[4]),mr.x+isz+26,mr.y+8,mr.w-isz-40,on and P.text or c,UIFont.Medium)
  line(ui,T(m[5],m[6]),mr.x+isz+26,mr.y+10+lh(UIFont.Medium),mr.w-isz-40,P.muted)
  hit(ui,mr,function() B.shop.mode=m[1] end)
  y=y+mh+10
 end
 y=y+6
 line(ui,F('BankBoxPrice2','Price: %s',money(b.price)),x0,y,w0*.5,gold);right(ui,F('BankAfter','New balance: %s',money(bal-b.price)),x0+w0,y,w0*.5,can and P.muted or red)
 y=y+lh()+10
 local mode=B.shop.mode;local ok=can and mode~=nil
 local pr={x=x0,y=y,w=w0,h=clamp(r.y+r.h-y-18,48,64)};local hov=inside(mx,my,pr) and ok
 local g=PDA.Animated() and ok and (.5+.5*math.sin(t*4)) or 0
 if g>0 then Skin.Rounded(ui,pr.x-3,pr.y-3,pr.w+6,pr.h+6,12,gold,.08+.12*g) end
 Skin.Rounded(ui,pr.x,pr.y,pr.w,pr.h,10,ok and (hov and {1,.78,.22} or {.90,.62,.12}) or P.screen,1)
 local lab=not can and T('BankNoFunds','Not enough money in the bank') or not mode and T('BankPickMode','Choose how you want it') or
  mode=='gift' and T('BankGiftNext','CHOOSE WHO GETS IT') or F('BankPayBox','PAY %s',money(b.price))
 centre(ui,lab,pr.x+pr.w/2,pr.y+(pr.h-lh(UIFont.Medium))/2,pr.w-20,ok and {.2,.08,0} or P.muted,UIFont.Medium)
 if ok then hit(ui,pr,function()
  if mode=='gift' then B.shop.step='gift';B.shop.to=nil;B.players=nil;B.Ask('Players',{})
  else B.lastBuy={id=b.id,price=b.price};B.Ask('BuyBox',{id=b.id,mode=mode}) end   -- 1.0.11: OPEN ANOTHER buys this box again
 end) end
end
-- the gift: who, a message, the preview, then pay and send
function B.GiftStep(ui,r,b,mx,my,t)
 local s=B.state;local bal=tonumber(s.bal) or 0
 line(ui,T('BankGiftTitle','SEND IT AS A GIFT'),r.x,r.y,r.w-50,gold,UIFont.Medium)
 local y=r.y+lh(UIFont.Medium)+10
 local lw=math.floor(r.w*.45);local lst={x=r.x,y=y,w=lw,h=math.floor(r.h*.62)}
 Skin.Rounded(ui,lst.x,lst.y,lst.w,lst.h,8,P.row,.6);line(ui,T('BankGiftWho','Survivors online'),lst.x+10,lst.y+8,lst.w-20,P.muted)
 local py=lst.y+16+lh();local rh=math.max(30,lh()+16)
 local pl=B.players
 if pl==nil then line(ui,T('BankConnecting','Connecting to the bank...'),lst.x+10,py,lst.w-20,P.muted)
 elseif #pl==0 then para(ui,T('BankGiftNobody','No other survivor is online right now.'),lst.x+10,py,lst.w-20,P.muted,UIFont.Small,3)
 else
  for _,q in ipairs(pl) do
   if py+rh>lst.y+lst.h-4 then break end
   local rr={x=lst.x+6,y=py,w=lst.w-12,h=rh};local on=B.shop.to==q.u;local hov=inside(mx,my,rr)
   Skin.Rounded(ui,rr.x,rr.y,rr.w,rr.h,6,on and P.buttonHover or hov and P.button or P.screen,1)
   if on then ui:drawRectBorder(rr.x,rr.y,rr.w,rr.h,1,gold[1],gold[2],gold[3]) end
   local ic=rh-8;Skin.Rounded(ui,rr.x+4,rr.y+4,ic,ic,ic/2,{.10,.25,.18},1);centre(ui,tostring(q.n or q.u):sub(1,1):upper(),rr.x+4+ic/2,rr.y+4+(ic-lh())/2,ic,P.accent)
   line(ui,tostring(q.n or q.u),rr.x+ic+12,rr.y+(rh-lh())/2,rr.w-ic-20,on and P.text or P.accent)
   hit(ui,rr,function() B.shop.to=q.u;B.shop.toName=q.n end)
   py=py+rh+4
  end
 end
 -- the message
 local mx0=r.x+lw+12;local mw=r.w-lw-12
 line(ui,T('BankGiftMsg','Your message'),mx0,y,mw,P.muted);local fh=lh()+12
 local f=field('giftMsg',200);place(f,ui,{x=mx0,y=y+lh()+6,w=mw,h=fh})
 local msg=fieldText(f)
 -- the preview: a mail with the box in it
 local pv={x=mx0,y=y+lh()+fh+16,w=mw,h=lst.h-(lh()+fh+16)}
 Skin.Rounded(ui,pv.x,pv.y,pv.w,pv.h,8,{.04,.04,.02},1);ui:drawRectBorder(pv.x,pv.y,pv.w,pv.h,.6,gold[1],gold[2],gold[3])
 glyph(ui,'Mail',pv.x+10,pv.y+10,lh()+6,gold);line(ui,T('BankGiftPreview','PREVIEW'),pv.x+lh()+24,pv.y+12,pv.w-lh()-30,gold)
 local qy=pv.y+lh()+26
 line(ui,T('MailTo','To')..': '..tostring(B.shop.toName or '-'),pv.x+12,qy,pv.w-24,B.shop.to and P.text or P.muted);qy=qy+lh()+6
 line(ui,F('BankGiftBox','A Mystery Box: %s',boxName(b)),pv.x+12,qy,pv.w-24,gold);qy=qy+lh()+6
 para(ui,msg~='' and ('"'..msg..'"') or T('BankGiftNoMsg','(no message)'),pv.x+12,qy,pv.w-24,msg~='' and P.text or P.muted,UIFont.Small,math.max(1,math.floor((pv.y+pv.h-qy-6)/(lh()+2))))
 -- back / send
 local by=lst.y+lst.h+14;local bh=clamp(r.y+r.h-by,46,64)
 button(ui,{x=r.x,y=by,w=110,h=bh},T('BankBack2','BACK'),function() B.shop.step=nil end,nil,false,false,mx,my)
 local ok=B.shop.to~=nil and bal>=b.price
 local sr={x=r.x+120,y=by,w=r.w-120,h=bh};local hov=inside(mx,my,sr) and ok
 Skin.Rounded(ui,sr.x,sr.y,sr.w,sr.h,10,ok and (hov and {1,.78,.22} or {.90,.62,.12}) or P.screen,1)
 centre(ui,ok and F('BankGiftSend','PAY %s AND SEND THE GIFT',money(b.price)) or (bal<b.price and T('BankNoFunds','Not enough money in the bank') or T('BankGiftPick','Choose who gets it')),
  sr.x+sr.w/2,sr.y+(sr.h-lh(UIFont.Medium))/2,sr.w-20,ok and {.2,.08,0} or P.muted,UIFont.Medium)
 if ok then hit(ui,sr,function() B.Ask('BuyBox',{id=b.id,mode='gift',to=B.shop.to,note=msg});B.giftNote=msg end) end
end
-- after a purchase: the box drops into the backpack, or flies away in an envelope
local function shopAnim(ui,area,t)
 local a=B.anim;if not a then return end
 local el=t-a.at;local dur=a.kind=='gift' and 2.6 or 2.0
 if el>dur then B.anim=nil;return end
 ui:drawRect(area.x,area.y,area.w,area.h,.55*clamp(el/.2,0,1)*clamp((dur-el)/.3,0,1),0,0,0)
 local cx,cy=area.x+area.w/2,area.y+area.h*.45;local tex=TC.ItemIcon(a.item)
 local function ease(u) u=clamp(u,0,1);return 1-(1-u)^3 end
 if a.kind=='deliver' then
  local bx,by=cx,area.y+area.h*.72;glyph(ui,'Weight',bx-50,by-50,100,P.accent)
  local u=ease(el/1.1);local s=96*(1-.6*u);local x=cx;local y=cy-90+(by-20-(cy-90))*u
  if tex then ui:drawTextureScaled(tex,x-s/2,y-s/2,s,s,1-.8*clamp((el-1.2)/.5,0,1),1,1,1) end
  if el>1.1 then centre(ui,T('BankDelivered','Delivered to your inventory'),cx,by+60,area.w-40,green,UIFont.Large,clamp((el-1.1)/.3,0,1)) end
 else
  local u=ease(el/.8);local s=110*(1-.5*u)
  if el<.9 then if tex then ui:drawTextureScaled(tex,cx-s/2,cy-s/2,s,s,1,1,1,1) end end
  local env=clamp((el-.6)/.4,0,1);local fly=ease((el-1.1)/1.0)
  local ex=cx+fly*area.w*.38;local ey=cy-fly*area.h*.30-math.sin(fly*math.pi)*40;local es=90*(1-.5*fly)
  if env>0 then glyph(ui,'Mail',ex-es/2,ey-es/2,es,gold,env*(1-clamp((el-2.1)/.4,0,1))) end
  for q=1,8 do local qq=math.max(0,fly-q*.05);local tx=cx+qq*area.w*.38;local ty=cy-qq*area.h*.30-math.sin(qq*math.pi)*40;if fly>0 then ui:drawRect(tx-2,ty-2,4,4,.5*(1-q/9),gold[1],gold[2],gold[3]) end end
  if el>1.0 then centre(ui,F('BankGiftSent','Gift sent to %s',tostring(a.toName or a.to or '')),cx,area.y+area.h*.75,area.w-40,gold,UIFont.Large,clamp((el-1)/.3,0,1)) end
 end
end
local function boxes(ui,area,mx,my,t)
 shopCards(ui,area,mx,my,t)
 if B.shop.sel then purchase(ui,area,mx,my,t) end
 shopAnim(ui,area,t)
end
----------------------------------------------------------------------------
-- CASINO: the LUCKY SURVIVOR slot machine. The cabinet fills the page: the marquee and the shared jackpot on top, the
-- three reels with the lever and the paytable glass, the win display, and the deck with the bet chips and SPIN.
-- The server picks where the reels stop; the balance and the win show only once the last reel has stopped.
----------------------------------------------------------------------------
B.reel={1,1,1}   -- where each reel stands (a stop number; fractions while it turns)
B.bounce={0,0,0}
local SPEED=19   -- stops per second while spinning
local BETS={1,2,5,10,25,50,100,250,500,1000,2500,5000,10000,25000,50000,100000}
local function maxBet() return math.max(1,tonumber(B.state and B.state.maxBet) or 1) end
local function betStep(dir)
 local i=1;for k,v in ipairs(BETS) do if v<=B.bet then i=k end end
 i=clamp(i+dir,1,#BETS);B.bet=math.min(maxBet(),BETS[i])
end
-- the chips on the deck: up to six bets the machine takes, the highest last
-- 1.0.11 (user): the chips go up to $1,000 ($500 among them); any other bet is typed on the bet itself
local CHIPS={10,50,100,250,500,1000}
local function chips()
 local out={};for _,v in ipairs(CHIPS) do if v<=maxBet() then out[#out+1]=v end end
 if #out==0 then out[1]=maxBet() end
 return out
end
-- the most this survivor can bet now: the machine's maximum or the bank balance
local function canBet() return math.max(1,math.min(maxBet(),math.floor(tonumber(B.state and B.state.bal) or 0))) end
function B.StartSpin()
 local s=B.state;if B.spin or not s then return end
 B.betType=nil   -- 1.0.11: a typed bet is done
 local max=tonumber(s.maxBet) or 0;if max<=0 then return end
 B.bet=clamp(B.bet,1,max);if (tonumber(s.bal) or 0)<B.bet then B.Status(T('BankNoFunds','Not enough money in the bank'),false);sound('Deny');return end
 B.spin={t0=now(),from={B.reel[1],B.reel[2],B.reel[3]},bet=B.bet,bal0=tonumber(s.bal) or 0,jp0=tonumber(s.jackpot) or 0,stopped={},lever=now()}
 B.win=nil;sound('SlotSpin');B.Ask('Spin',{bet=B.bet})
end
local function ease(u) return 1-(1-u)^3 end
local function updateSpin(t)
 local sp=B.spin;if not sp then return end
 if not sp.result and not sp.failed and t-sp.t0>5 then sp.failed='BankFailed';B.Status(T('BankFailed','The bank could not do that'),false) end
 if (sp.result or sp.failed) and not sp.plan then
  -- plan every reel's stop once the answer is here (left to right, never before 1 s of spinning)
  sp.plan={};local ta=t
  for k=1,3 do
   local pa=sp.from[k]+SPEED*(ta-sp.t0);local T1=math.max(sp.t0+1.1+.5*(k-1),ta+.35+.45*(k-1))
   if sp.result and sp.result.kind and k==3 and sp.result.x and sp.result.x>=12 then T1=T1+.6 end   -- a big one: the last reel teases
   local target=sp.failed and math.floor(pa)+3 or sp.result.stops[k]
   local F1=target;while F1<pa+SPEED*(T1-ta)/3 do F1=F1+BD.STOPS end
   sp.plan[k]={a=ta,pa=pa,T=T1,F=F1}
  end
 end
 local done=0
 for r=1,3 do
  if sp.stopped[r] then done=done+1
  else
   local pl=sp.plan and sp.plan[r]
   if not pl then B.reel[r]=sp.from[r]+SPEED*(t-sp.t0)
   elseif t>=pl.T then B.reel[r]=pl.F;sp.stopped[r]=t;B.bounce[r]=t;sound('SlotStop');done=done+1
   else B.reel[r]=pl.pa+(pl.F-pl.pa)*ease((t-pl.a)/math.max(.01,pl.T-pl.a)) end
  end
 end
 if done==3 and sp.plan then
  local res=sp.result;B.spin=nil
  for r=1,3 do local i=math.floor(B.reel[r]+.5)-1;B.reel[r]=i-math.floor(i/BD.STOPS)*BD.STOPS+1 end
  if res and (tonumber(res.win) or 0)>0 then
   B.win={amount=res.win,kind=res.kind,x=res.x or 0,at=t,jp=res.jp,from=sp.bal0-sp.bet}
   if res.kind=='jackpot' then sound('SlotJackpot');B.burst(nil,nil,70,'Coin')
   elseif (res.x or 0)>=25 then sound('SlotJackpot');B.burst(nil,nil,40,'Coin')
   else sound('SlotWin');B.burst(nil,nil,math.min(24,6+(res.x or 1)*2),'Coin') end
  elseif res then B.win={amount=0,at=t,from=sp.bal0-sp.bet} end
  if sp.news then B.Status(sp.news,true) end
 end
end
-- which reels made the win (lit on the payline)
local function winners(w)
 if not w or w.amount<=0 then return {} end
 local a,b,c=BD.Symbol(1,B.reel[1]),BD.Symbol(2,B.reel[2]),BD.Symbol(3,B.reel[3])
 if w.kind=='three' or w.kind=='jackpot' then return {true,true,true} end
 if w.kind=='pair' then return {true,true,false} end
 return {a=='D',b=='D',c=='D'}
end
local function lamp(ui,x,y,s,on,c) ui:drawRect(x-s/2,y-s/2,s,s,on and 1 or .25,c[1],c[2],c[3]) end
-- the reels, the lever and the win display inside the given box
local function reels(ui,r,mx,my,t)
 local anim=PDA.Animated();local lever=44;local gap=10
 local winH=lh(UIFont.Large)+16
 local rw=r.w-lever-12;local ww=math.floor((rw-2*gap)/3)
 local cell=math.floor(math.min(ww*.95,(r.h-winH-14)/3));cell=clamp(cell,40,150)
 local wh=cell*3;local wy=r.y+math.max(0,math.floor((r.h-winH-14-wh)/2));local mid=wy+wh/2
 local gx=r.x;local w=B.win;local lit=winners(w)
 for k=1,3 do
  local wx=gx+(k-1)*(ww+gap)
  Skin.Rounded(ui,wx-5,wy-5,ww+10,wh+10,9,{.05,.01,.01},1)
  ui:drawRect(wx,wy,ww,wh,1,.94,.91,.84)
  for g=0,5 do local a=.22-.036*g;ui:drawRect(wx,wy+g*cell/6,ww,cell/6,a,0,0,0);ui:drawRect(wx,wy+wh-(g+1)*cell/6,ww,cell/6,a,0,0,0) end
  local moving=B.spin and not B.spin.stopped[k]
  local bt=t-(B.bounce[k] or 0);local off=(not moving and bt<.28) and -math.sin(bt/.28*math.pi)*cell*.10 or 0
  local pos=B.reel[k];local base=math.floor(pos);local frac=pos-base
  local top,bot=wy+2,wy+wh-2
  for j=-2,2 do
   local idx=base-j;local yc=mid+(j+frac)*cell+off
   if yc>wy-cell*.5 and yc<wy+wh+cell*.5 then
    local sk=BD.Symbol(k,idx);local a=clamp(1-math.abs(yc-mid)/(cell*1.9),.25,1);local sz=math.floor(cell*.80)
    if j==0 and lit[k] and anim and w and t-w.at<4 then
     local g=.5+.5*math.sin((t-w.at)*10);local gy1=math.max(top,yc-cell/2+4);local gy2=math.min(bot,yc+cell/2-4)
     if gy2>gy1 then Skin.Rounded(ui,wx+4,gy1,ww-8,gy2-gy1,10,gold,.18+.25*g) end
    end
    if moving then drum(ui,sk,wx+(ww-sz)/2,yc-sz/2-cell*.18,sz,a*.22,top,bot);drum(ui,sk,wx+(ww-sz)/2,yc-sz/2+cell*.18,sz,a*.22,top,bot) end
    drum(ui,sk,wx+(ww-sz)/2,yc-sz/2,sz,moving and a*.6 or a,top,bot)
   end
  end
  ui:drawRectBorder(wx-5,wy-5,ww+10,wh+10,.95,gold[1],gold[2],gold[3])
  -- lamps along the window sides (they chase while the reels run, flash on a win)
  for q=0,5 do
   local on=(B.spin and mod(math.floor(t*12)+q+k,2)==0) or (w and w.amount>0 and t-w.at<3 and mod(math.floor((t-w.at)*8),2)==0) or false
   lamp(ui,wx-9,wy+cell*.25+q*(wh-cell*.5)/5,5,on,{1,.85,.45});lamp(ui,wx+ww+9,wy+cell*.25+q*(wh-cell*.5)/5,5,on,{1,.85,.45})
  end
 end
 -- the payline
 local flash=w and w.amount>0 and t-w.at<3 and anim and mod(math.floor((t-w.at)*8),2)==0
 local pc=flash and gold or {.95,.20,.18};local x1=gx-14;local x2=gx+3*ww+2*gap+14
 ui:drawRect(x1,mid-1,x2-x1,3,.85,pc[1],pc[2],pc[3])
 ui:drawRect(x1-8,mid-7,8,15,1,pc[1],pc[2],pc[3]);ui:drawRect(x2,mid-7,8,15,1,pc[1],pc[2],pc[3])
 -- the lever (pull it or press SPIN)
 local lx=r.x+r.w-lever/2;local pull=B.spin and t-B.spin.lever<.5 and (1-math.abs((t-B.spin.lever)/.25-1)) or 0
 local top=wy+12+pull*(wh-40);local lr={x=lx-lever/2,y=wy-12,w=lever,h=wh+24}
 Skin.Rounded(ui,lx-8,wy+wh*.35,16,wh*.3,6,{.10,.10,.12},1)
 ui:drawRect(lx-4,math.min(top,mid),8,math.abs(mid-top)+2,1,.62,.62,.66)
 local hov=inside(mx,my,lr) and not B.spin
 Skin.Rounded(ui,lx-16,top-16,32,32,16,hov and {1,.45,.40} or {.92,.16,.14},1);ui:drawRect(lx-8,top-10,7,7,.65,1,1,1)
 if not B.spin and (tonumber(B.state.maxBet) or 0)>0 then hit(ui,lr,B.StartSpin,true) end
 -- the win display (the win counts up once the reels stopped)
 local dr={x=gx,y=wy+wh+14,w=3*ww+2*gap,h=winH}
 Skin.Rounded(ui,dr.x,dr.y,dr.w,dr.h,7,{.02,.01,.01},1);ui:drawRectBorder(dr.x,dr.y,dr.w,dr.h,.7,gold[1],gold[2],gold[3])
 local msg,mc
 if B.spin then msg=string.format('%s  %s',money(B.spin.bet),string.rep('.',1+mod(math.floor(t*4),3)));mc=P.muted
 elseif w and w.amount>0 then
  local shown=math.floor(w.amount*clamp((t-w.at)/1.2,0,1))
  msg=w.kind=='jackpot' and F('BankJackpotWin','JACKPOT! %s',money(shown)) or F('BankWin','WIN %s',money(shown));mc=gold
 elseif w then msg=T('BankNoWin','No luck this time');mc=P.muted
 else msg=T('BankPlaceBet','Place your bet and pull the lever');mc=P.muted end
 centre(ui,msg,dr.x+dr.w/2,dr.y+8,dr.w-20,mc,UIFont.Large)
 -- big wins: a banner over the reels
 if w and w.amount>0 and t-w.at<3.5 and (w.kind=='jackpot' or (w.x or 0)>=25) then
  local s=w.kind=='jackpot' and T('BankJackpotBanner','JACKPOT!') or (w.x or 0)>=80 and T('BankMegaWin','MEGA WIN!') or T('BankBigWin','BIG WIN!')
  local k=anim and (1+.08*math.sin((t-w.at)*9)) or 1;local bh=lh(UIFont.Large)+20;local bw2=math.min(dr.w,width(s,UIFont.Large)*1.6+60)
  local bx=gx+(3*ww+2*gap-bw2)/2;local by=mid-bh/2
  Skin.Rounded(ui,bx,by,bw2,bh,10,{.30,.05,.02},.92);for e=0,2 do ui:drawRectBorder(bx-e,by-e,bw2+2*e,bh+2*e,.9-.25*e,gold[1],gold[2],gold[3]) end
  centre(ui,s,bx+bw2/2,by+10,bw2-20,{gold[1]*k,gold[2]*k,math.min(1,gold[3]*k)},UIFont.Large)
 end
 return dr.y+dr.h
end
-- the paytable glass inside the cabinet
local function paytable(ui,r)
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,8,{.06,.01,.02},.9);ui:drawRectBorder(r.x,r.y,r.w,r.h,.6,gold[1],gold[2],gold[3])
 centre(ui,T('BankPaytable','PAYTABLE'),r.x+r.w/2,r.y+8,r.w-16,gold)
 local rows=#BD.ORDER+3;local y=r.y+16+lh();local isz=clamp(math.floor((r.y+r.h-y-lh()*3-20)/rows)-4,12,30)
 for _,k in ipairs(BD.ORDER) do
  for i=0,2 do symbol(ui,k,r.x+10+i*(isz+2),y,isz) end
  local pt=B.state.pays or BD.DefaultPaytable()
  right(ui,'x'..tostring(pt.three[k] or 0),r.x+r.w-10,y+(isz-lh())/2,60,k=='D' and gold or P.text)
  y=y+isz+4
 end
 local pt2=B.state.pays or BD.DefaultPaytable()
 local extra={{'C','C',pt2.cc or 0,T('BankPayAny2','Two cherries')},{'D','D',pt2.dd or 0,T('BankPay2D','Two diamonds')},{'D',nil,pt2.d1 or 0,T('BankPay1D','One diamond')}}
 for _,e in ipairs(extra) do
  for i=1,2 do if e[i] then symbol(ui,e[i],r.x+10+(i-1)*(isz+2),y,isz) end end
  line(ui,e[4],r.x+14+3*(isz+2),y+(isz-lh())/2,r.w-3*(isz+2)-70,P.muted)
  right(ui,'x'..e[3],r.x+r.w-10,y+(isz-lh())/2,50,P.text);y=y+isz+4
 end
 local room=math.max(1,math.floor((r.y+r.h-6-(y+4))/(lh()+2)))
 para(ui,T('BankJackpotRule','Three diamonds also win the jackpot: all of it with the MAX BET.'),r.x+10,y+4,r.w-20,{1,.55,.45},UIFont.Small,math.min(3,room))
end
-- a casino chip: the body tinted with the chip's colour, the white inserts, ring and inlay over it, the value in the
-- middle; it stands on a shadow, rises a little under the mouse and sits up high with a gold glow when chosen
local CHIP_COL={{.85,.16,.16},{.18,.42,.92},{.16,.66,.32},{.14,.14,.17},{.58,.22,.76},{.95,.66,.10},{.92,.36,.62},{.95,.44,.12}}   -- 1.0.11: + pink, orange
-- 1.0.11: one colour per chip - $10 blue, $50 green, $100 black, $250 pink, $500 purple, $1K gold, above orange
local function chipCol(v) return CHIP_COL[(v<=1 and 1) or (v<=10 and 2) or (v<=50 and 3) or (v<=100 and 4) or (v<=250 and 7) or (v<=500 and 5) or (v<=1000 and 6) or 8] end
local chipTex,chipTop=nil,nil
local function chip(ui,cx,cy,rad,v,on,hov,t)
 local c=chipCol(v)
 if chipTex==nil then chipTex=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_BankChip.png') or false;chipTop=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_BankChipTop.png') or false end
 local lift=on and 7 or hov and 3 or 0;local y=cy-lift
 -- the shadow on the table, and the stack edge under a raised chip
 Skin.Rounded(ui,cx-rad*.95,cy+rad*.55,rad*1.9,rad*.6,rad*.3,{0,0,0},.45)
 if lift>0 then for e=1,lift,2 do Skin.Rounded(ui,cx-rad,y-rad+e,2*rad,2*rad,rad,{c[1]*.45,c[2]*.45,c[3]*.45},1) end end
 if on then
  local g=PDA.Animated() and (.5+.5*math.sin((t or 0)*5)) or .6
  Skin.Rounded(ui,cx-rad-6,y-rad-6,2*rad+12,2*rad+12,rad+6,gold,.20+.25*g)
 end
 if chipTex and chipTop then
  ui:drawTextureScaled(chipTex,cx-rad,y-rad,2*rad,2*rad,1,c[1],c[2],c[3])
  ui:drawTextureScaled(chipTop,cx-rad,y-rad,2*rad,2*rad,1,1,1,1)
 else
  Skin.Rounded(ui,cx-rad,y-rad,2*rad,2*rad,rad,c,1)
  Skin.Rounded(ui,cx-rad*.5,y-rad*.5,rad,rad,rad*.5,{.97,.96,.92},1)
 end
 local s=v>=1000 and (math.floor(v/1000)..'K') or tostring(v)
 centre(ui,s,cx,y-lh()/2,rad*.9,{c[1]*.7,c[2]*.7,c[3]*.7})
end
local function deck(ui,r,mx,my,t)
 local s=B.state;local anim=PDA.Animated()
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,10,{.10,.10,.12},1);ui:drawRectBorder(r.x,r.y,r.w,r.h,.7,gold[1],gold[2],gold[3])
 local spinW=math.min(260,math.floor(r.w*.30));local left=r.w-spinW-24
 -- bet chips
 local list=chips();local rad=clamp(math.floor(math.min(r.h*.34,(left*.62)/(#list*2.4))),16,34)
 line(ui,T('BankBet','BET'),r.x+14,r.y+8,100,P.muted)
 local cy=r.y+r.h/2+lh()*.3;local cx0=r.x+14+rad
 for i,v in ipairs(list) do
  local cx=cx0+(i-1)*rad*2.4;local on=B.bet==v;local cr={x=cx-rad,y=cy-rad,w=2*rad,h=2*rad};local hov=inside(mx,my,cr)
  chip(ui,cx,cy,rad,v,on,hov,t)
  if not B.spin then hit(ui,cr,function() B.bet=v;B.betType=nil end) end
 end
 -- the bet itself with - / + and MAX
 local bx=cx0+#list*rad*2.4;local bw=math.max(40,math.floor(r.h*.5));local vh=bw
 local vw=math.max(110,r.x+r.w-spinW-24-bx-2*bw-12-90);local by=cy-vh/2
 button(ui,{x=bx,y=by,w=bw,h=vh},'-',function() betStep(-1) end,gold,B.spin~=nil,false,mx,my)
 local vr={x=bx+bw+6,y=by,w=vw,h=vh};Skin.Rounded(ui,vr.x,vr.y,vr.w,vr.h,6,{.02,.01,.01},1);ui:drawRectBorder(vr.x,vr.y,vr.w,vr.h,.7,gold[1],gold[2],gold[3])
 -- 1.0.12 (user): the bet is never typed - it changes only with - / +, the chips and MAX BET (no text field here)
 B.betType=nil;B.betTyped=nil
 centre(ui,money(B.bet),vr.x+vr.w/2,vr.y+(vh-lh(UIFont.Medium))/2,vr.w-10,gold,UIFont.Medium)
 button(ui,{x=vr.x+vr.w+6,y=by,w=bw,h=vh},'+',function() betStep(1) end,gold,B.spin~=nil,false,mx,my)
 local mxr={x=vr.x+vr.w+12+bw,y=by,w=84,h=vh}
 button(ui,mxr,T('BankMaxBet','MAX BET'),function() B.bet=math.max(1,math.min(maxBet(),math.floor(tonumber(s.bal) or 0))) end,amber,B.spin~=nil,B.bet==maxBet(),mx,my)
 -- SPIN: a big lit key that breathes when it can be pressed and sinks while the reels run
 local sr={x=r.x+r.w-spinW-12,y=r.y+8,w=spinW,h=r.h-16}
 local can=not B.spin and (tonumber(s.bal) or 0)>=B.bet;local hov=inside(mx,my,sr) and can
 local press=B.spin and 3 or 0;local br=sr.y+press
 local g=anim and can and (.5+.5*math.sin(t*4)) or 0
 if g>0 then for e=1,3 do Skin.Rounded(ui,sr.x-e*3,sr.y-e*3,sr.w+e*6,sr.h+e*6,14+e*3,gold,(.10+.10*g)/e) end end
 Skin.Rounded(ui,sr.x,br+4,sr.w,sr.h-4,14,{.30,.16,.02},1)
 Skin.Rounded(ui,sr.x,br,sr.w,sr.h-6,14,can and (hov and {1,.78,.20} or {.92,.62,.10}) or {.32,.26,.16},1)
 Skin.Rounded(ui,sr.x+6,br+4,sr.w-12,(sr.h-6)*.42,10,{1,1,1},can and .22 or .06)
 if can and anim then   -- a shine sweeping across
  local k=mod(t,2.6)/2.6;local sx=sr.x+8+k*(sr.w-40)
  ui:drawRect(sx,br+6,14,sr.h-18,.18,1,1,1);ui:drawRect(sx+18,br+6,5,sr.h-18,.12,1,1,1)
 end
 ui:drawRectBorder(sr.x,br,sr.w,sr.h-6,can and 1 or .35,1,.92,.6)
 local label=B.spin and T('BankSpinning','SPINNING') or T('BankSpin','SPIN')
 centre(ui,label,sr.x+sr.w/2,br+(sr.h-6)/2-lh(UIFont.Large)*.62,sr.w-20,can and {.22,.08,0} or {.75,.66,.5},UIFont.Large)
 centre(ui,money(B.bet),sr.x+sr.w/2,br+(sr.h-6)/2+lh(UIFont.Large)*.38,sr.w-20,can and {.30,.12,0} or {.6,.55,.45})
 if can then hit(ui,sr,B.StartSpin,true) end
end
local function casino(ui,area,mx,my,t)
 local s=B.state
 if (tonumber(s.maxBet) or 0)<=0 then
  PDA.Panel(ui,area.x,area.y,area.w,area.h,P.edge)
  glyph(ui,'Slots',area.x+area.w/2-32,area.y+40,64,P.muted)
  centre(ui,T('BankSlotsOffText','The casino is closed on this server.'),area.x+area.w/2,area.y+120,area.w-40,P.muted,UIFont.Medium);return
 end
 local anim=PDA.Animated()
 -- the cabinet
 local r=area
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,14,{.16,.03,.05},1);Skin.Rounded(ui,r.x+4,r.y+4,r.w-8,r.h-8,12,{.26,.06,.07},1)
 ui:drawRectBorder(r.x,r.y,r.w,r.h,.9,gold[1],gold[2],gold[3])
 -- marquee with chasing lights, the shared jackpot on its right
 local mh=lh(UIFont.Large)+22;local m={x=r.x+12,y=r.y+10,w=r.w-24,h=mh}
 Skin.Rounded(ui,m.x,m.y,m.w,m.h,10,{.08,.01,.02},1)
 local nl=math.max(10,math.floor(m.w/22));local step=anim and math.floor(t*9) or 0
 for i=0,nl-1 do
  local on=mod(i+step,3)==0;local lx=m.x+8+i*(m.w-16)/(nl-1)
  lamp(ui,lx,m.y+5,6,on,{1,.9,.5});lamp(ui,lx,m.y+m.h-5,6,not on,{1,.9,.5})
 end
 local jw=math.floor(m.w*.40);local jr={x=m.x+m.w-jw-12,y=m.y+10,w=jw,h=m.h-20}
 local pulse=anim and (.85+.15*math.sin(t*3)) or 1
 line(ui,T('BankSlotTitle','LUCKY SURVIVOR'),m.x+18,m.y+11,m.w-jw-50,{gold[1]*pulse,gold[2]*pulse,gold[3]*pulse},UIFont.Large)
 Skin.Rounded(ui,jr.x,jr.y,jr.w,jr.h,6,{.02,0,0},1);ui:drawRectBorder(jr.x,jr.y,jr.w,jr.h,.8,1,.3,.25)
 local jpGlow=anim and (.8+.2*math.sin(t*5)) or 1
 centre(ui,T('BankJackpot','JACKPOT')..'  '..money(B.Jackpot()),jr.x+jr.w/2,jr.y+(jr.h-lh(UIFont.Medium))/2,jr.w-14,{1,.35*jpGlow+.1,.28},UIFont.Medium)
 -- the deck at the bottom, the reels and the paytable between
 local dh=clamp(math.floor(r.h*.20),74,120);local dk={x=r.x+12,y=r.y+r.h-dh-10,w=r.w-24,h=dh}
 local mid={x=r.x+16,y=m.y+m.h+12,w=r.w-32,h=dk.y-12-(m.y+m.h+12)}
 local pw=clamp(math.floor(mid.w*.24),190,300)
 reels(ui,{x=mid.x+8,y=mid.y,w=mid.w-pw-22,h=mid.h},mx,my,t)
 paytable(ui,{x=mid.x+mid.w-pw,y=mid.y,w=pw,h=mid.h})
 deck(ui,dk,mx,my,t)
 -- jackpot: the cabinet flashes
 local w=B.win
 if w and w.kind=='jackpot' and t-w.at<4 and anim and mod(math.floor((t-w.at)*6),2)==0 then
  for e=0,3 do ui:drawRectBorder(r.x-e*3,r.y-e*3,r.w+e*6,r.h+e*6,.9-.2*e,gold[1],gold[2],gold[3]) end
 end
end
----------------------------------------------------------------------------
-- The page.
----------------------------------------------------------------------------
local VIEWS={{id='account',key='BankTabAccount',label='ACCOUNT',icon='Coin'},{id='transfer',key='BankTabTransfer',label='TRANSFER',icon='Transfer'},{id='market',key='BankTabMarket',label='MARKET',icon='Chart'},
 {id='boxes',key='BankTabBoxes',label='MYSTERY BOXES',icon='Parcel'},{id='pawn',key='BankTabPawn',label='PAWN',icon='Pawn'},{id='casino',key='BankTabCasino',label='CASINO',icon='Slots'},{id='forge',key='BankTabForge',label='FORGE',icon='Forge'}}   -- 1.0.12: the FORGE
-- 1.0.12: a part of the bank switched off on this world (the server's word in the snapshot, else the settings) is gone
function B.Part(id)
 local s=B.state;if s and type(s.parts)=='table' and s.parts[id]~=nil then return s.parts[id]~=false end
 local ok,BP=pcall(require,'PRPGE_BankParts');if ok and type(BP)=='table' then return BP.On(id) end;return true
end
function B.ViewOn(id) local ok,BP=pcall(require,'PRPGE_BankParts');local part=ok and type(BP)=='table' and BP.VIEW[id];return not part or B.Part(part) end
function B.Views() local out={};for _,v in ipairs(VIEWS) do if B.ViewOn(v.id) then out[#out+1]=v end end;return out end
local lastT=nil
-- 1.0.10: the header (back, the bank, the balance) and the tab bar
local function header(ui,r,mx,my,t)
 local hh=math.max(64,lh(UIFont.Large)+lh()+22)
 PDA.Panel(ui,r.x,r.y,r.w,hh,P.edge)
 local back={x=r.x+10,y=r.y+(hh-36)/2,w=math.max(110,width(T('BankBack','< DOSSIER'))+24),h=36}
 button(ui,back,T('BankBack','< DOSSIER'),function() PDA.Tab='home' end,nil,false,false,mx,my)
 local ix=back.x+back.w+14;glyph(ui,'Bank',ix,r.y+(hh-44)/2,44,gold)
 line(ui,T('BankTitle','SURVIVOR.NET BANK'),ix+54,r.y+10,r.w*.4,gold,UIFont.Large)
 local p=player();local nm=''
 pcall(function() local d=p:getDescriptor();nm=tostring(d:getForename() or '')..' '..tostring(d:getSurname() or '') end)
 if nm==' ' or nm=='' then pcall(function() nm=tostring(p:getUsername() or '') end) end
 line(ui,F('BankAccountOf','Account of %s',nm),ix+54,r.y+14+lh(UIFont.Large),r.w*.4,P.muted)
 local s=B.state
 if s then
  local bx=r.x+r.w-14
  if s.opened then right(ui,money(B.Balance()),bx,r.y+8,r.w*.3,gold,UIFont.Large)
  else right(ui,T('BankNoAccountYet','NO ACCOUNT YET'),bx,r.y+10,r.w*.3,P.muted,UIFont.Medium) end
  right(ui,T('BankBalance','BALANCE')..'   '..F('BankCarried','Carried: %s',money(B.Carried())),bx,r.y+12+lh(UIFont.Large),r.w*.34,P.muted)
 end
 local ty=r.y+hh+10;local th=math.max(38,lh()+20);local tw=math.floor((r.w-3*8)/4)
 local app=s and s.opened and not B.creating
 if not app then th=-10 else
 for i,v in ipairs(B.Views()) do
  local vr={x=r.x+(i-1)*(tw+8),y=ty,w=tw,h=th};local on=B.view==v.id;local hov=inside(mx,my,vr)
  Skin.Rounded(ui,vr.x,vr.y,vr.w,vr.h,8,on and P.buttonHover or hov and P.button or P.screen,1)
  ui:drawRectBorder(vr.x,vr.y,vr.w,vr.h,on and .95 or hov and .7 or .35,gold[1],gold[2],gold[3])
  if on then ui:drawRect(vr.x+6,vr.y+vr.h-3,vr.w-12,2,1,gold[1],gold[2],gold[3]) end
  local lab=T(v.key,v.label);local gw=lh()+6;local lw=math.min(width(lab),vr.w-gw-24)
  local cx=vr.x+(vr.w-gw-8-lw)/2
  glyph(ui,v.icon,cx,vr.y+(vr.h-gw)/2,gw,on and gold or P.accent);line(ui,lab,cx+gw+8,vr.y+(vr.h-lh())/2,vr.w-gw-24,on and P.text or P.accent)
  hit(ui,vr,function() if B.view~=v.id and not B.spin then B.view=v.id;B.shop.sel=nil end end)
 end
 end
 return ty+th+10
end
-- a view: the 1.0.10 one (client/PRPGE_PDABankPro.lua); if it fails, the 1.0.9 one (the error goes to console.txt once)
local proOff={}
function B.View(name,fallback,...)
 if not proOff[name] then
  local okR,Pro=pcall(require,'PRPGE_PDABankPro')
  local fn=okR and type(Pro)=='table' and Pro[name]
  if fn then
   local ok,res=pcall(fn,B,...)
   if ok then return res end
   if B.Strict then error(res) end   -- the tests
   proOff[name]=true;print('[PRPGE Bank] '..tostring(name)..': '..tostring(res))
  end
 end
 if fallback then return fallback(...) end
end
function B.Flush()
 if #B.queue==0 then return end
 local q=B.queue;B.queue={};local p=player()
 for _,e in ipairs(q) do
  if p and PRPGE_SP_Bank then local ok,err=pcall(PRPGE_SP_Bank,p,e[1],e[2]);if not ok then print('[PRPGE Bank] '..tostring(e[1])..': '..tostring(err)) end end
 end
end
function B.Render(ui)
 B.Flush()
 ui._bkHits={};ui._lists={};ui._listScroll=ui._listScroll or {}
 local t=now();local dt=clamp(lastT and t-lastT or 0,0,.1);lastT=t
 local fresh=not B.seenAt or t-B.seenAt>1;B.seenAt=t   -- the page was just opened: ask now
 local every=(B.state and B.state.opened and (B.view=='market' or B.view=='pawn')) and 4 or 15   -- 1.0.10: the market page is live
 if fresh or not B.state or t-(B.state.at or 0)>every then B.Sync(fresh,every) end
 updateSpin(t)
 local mx,my=getMouseX()-ui:getAbsoluteX(),getMouseY()-ui:getAbsoluteY()
 -- the opening screens fit the screen as it is (no scrolling); the bank's own views keep their minimum height
 PDA.PAGE_MIN.bank=(B.state and B.state.opened and not B.creating and B.view~='boxes') and 640 or 0   -- the shop fits any screen too
 local r=PDA.PageRect(ui)
 local s=B.state
 if s and B.view and B.view~='account' and not B.ViewOn(B.view) then B.view='account' end   -- 1.0.12: its part was switched off
 if s and type(s.casino)=='table' and type(s.casino.wheel)=='table' and s.casino.wheel.box then B.view='casino' end   -- 1.0.11: a won box waits for its choice
 local top=B.View('Header',header,ui,r,mx,my,t)   -- 1.0.10: the header and the tab bar (header() is the 1.0.9 one)
 local area={x=r.x,y=top,w=r.w,h=r.y+r.h-top}
 if not s then line(ui,T('BankConnecting','Connecting to the bank...'),area.x+16,area.y+16,area.w-32,P.muted)
 elseif B.creating then creating(ui,area,mx,my,t)
 elseif not s.opened then B.View('Onboarding',onboarding,ui,area,mx,my,t)
 elseif B.view=='transfer' then B.View('Transfer',function(ui2,a2) line(ui2,T('BankXferSoloLong','Transfers work on multiplayer servers.'),a2.x+16,a2.y+16,a2.w-32,P.muted) end,ui,area,mx,my,t)   -- 1.0.10
 elseif B.view=='market' then B.View('Market',market,ui,area,mx,my,t,dt)
 elseif B.view=='boxes' then boxes(ui,area,mx,my,t)
 elseif B.view=='pawn' then local PW=PRPGE_PDAPawn;if PW and PW.Render then PW.Render(ui,area,mx,my,t) end   -- 1.0.12: the PAWN
 elseif B.view=='forge' then local FG=PRPGE_PDAForge;if FG and FG.Render then FG.Render(ui,area,mx,my,t) end   -- 1.0.12: the FORGE
 elseif B.view=='casino' then local CZ=PRPGE_PDACasino;if CZ and CZ.Render then CZ.Render(ui,area,mx,my,t,casino) else casino(ui,area,mx,my,t) end   -- 1.0.11: the casino lobby
 else B.View('Account',account,ui,area,mx,my,t,dt) end
 drawFx(ui,area.x+area.w/2,area.y+area.h*.45,dt)
 if B.status and t-B.statusAt<4 then
  local sw=math.min(width(B.status)+36,area.w-40);local sy=area.y+area.h-lh()-26
  Skin.Rounded(ui,area.x+(area.w-sw)/2,sy,sw,lh()+16,6,P.screen,.96)
  ui:drawRectBorder(area.x+(area.w-sw)/2,sy,sw,lh()+16,.6,(B.statusOk and P.phosphor or red)[1],(B.statusOk and P.phosphor or red)[2],(B.statusOk and P.phosphor or red)[3])
  centre(ui,B.status,area.x+area.w/2,sy+8,sw-20,B.statusOk and P.phosphor or red)
 end
end
function B.Click(ui,x,y)
 for i=#(ui._bkHits or {}),1,-1 do
  local h=ui._bkHits[i]
  if inside(x,y,h.r) then if not h.quiet then sound('Key') end;pcall(h.fn,ui);return true end
 end
 return false
end
-- 1.0.10: what client/PRPGE_PDABankPro.lua draws with (this page's own helpers and views)
B.ShopAnim=shopAnim   -- 1.0.11: the delivery animation, also for a box won on the wheel
B.U={line=line,right=right,centre=centre,wrap=wrap,para=para,glyph=glyph,key=key,button=button,hit=hit,inside=inside,width=width,lh=lh,
 money=money,price=price,pctText=pctText,commas=commas,clamp=clamp,mod=mod,now=now,sound=sound,item=item,
 field=field,place=place,fieldText=fieldText,setFieldText=setFieldText,holder=holder,acctNo=acctNo,card=card,keypad=keypad,feed=feed,
 logText=logText,ago=ago,badge=badge,riskOf=riskOf,moodOf=moodOf,company=company,KINDCOL=KINDCOL,LOGICON=LOGICON,
 gold=gold,red=red,green=green,amber=amber,VIEWS=VIEWS,player=player}
-- 1.0.12 (user: OPEN ANOTHER did nothing): a command asked while the bank page is not drawn (a box reveal over it)
-- leaves on the next tick in single player (cheap: nothing to do with an empty queue)
do local okT,Tick=pcall(require,'PRPGE_Tick');if okT and type(Tick)=='table' and Tick.Add then Tick.Add(function() if #B.queue>0 then B.Flush() end end,1,'BankFlush') end end
PRPGE_PDABank=B
return B
