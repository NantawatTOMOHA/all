-- v0.10.57/58: SURVIVOR.NET traders, client side: the last state the server sent
-- (traders, stock, wanted items, job boards, jobs in progress, money), the requests,
-- in-game countdowns and what each trader is saying (lines picked from her pools by
-- the relationship band and by what just happened). Nothing is decided here.
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
local TD=require 'PRPGE_TradersData'
local C={MODULE='PRPGETraders',state=nil,status=nil,statusAt=-100,statusOk=true,lines={}}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function now() return (getTimestampMs and getTimestampMs() or 0)/1000 end
local function hours() local ok,h=pcall(function() return getGameTime():getWorldAgeHours() end);return ok and tonumber(h) or 0 end
C.Hours=hours
local function player() return getSpecificPlayer and getSpecificPlayer(0) or nil end
local function T(key,fallback)
 local ok,s=pcall(getText,'UI_PRPGE_'..key);if ok and type(s)=='string' and s~='UI_PRPGE_'..key then return s end;return fallback
end
C.T=T
local function pda() local ok,D=pcall(require,'PRPGE_PDA');return ok and type(D)=='table' and D or nil end
function C.Ask(command,args)
 local p=player();if not p then return false end
 if single() then return PRPGE_SP_Traders and PRPGE_SP_Traders(p,command,args or {}) or false end
 if sendClientCommand then sendClientCommand(p,C.MODULE,command,args or {});return true end
 return false
end
local lastSync=-100
function C.Sync(force)
 local t=now();if not force and t-lastSync<4 then return false end
 lastSync=t;return C.Ask('Sync',{})
end
local function list(v) local out={};if type(v)=='table' then for i=1,#v do if type(v[i])=='table' then out[#out+1]=v[i] end end end;return out end
----------------------------------------------------------------------------
-- What the trader says: one line at a time from her pools (by band and moment).
----------------------------------------------------------------------------
local function pick(id,kind,band)
 local n=((TD.SAY[id] or {})[kind]) or 1
 local prev=C.lines[id];local k=1+(ZombRand and ZombRand(n) or 0)
 if n>1 and prev and prev.kind==kind and prev.n==k then k=k%n+1 end
 return k
end
function C.SayKey(id,kind,band,n) return 'TrSay_'..id..'_'..kind..'_'..tostring(band or 2)..'_'..tostring(n or 1) end
-- Set the trader's current line (the portrait gestures while she says it).
function C.Speak(id,kind,band)
 band=band or (C.Trader(id) and C.Trader(id).band) or 2
 local n=pick(id,kind,band)
 C.lines[id]={kind=kind,band=band,n=n,at=now(),text=T(C.SayKey(id,kind,band,n),T(C.SayKey(id,kind,2,1),'...'))}
 return C.lines[id]
end
function C.Line(id)
 local l=C.lines[id];local e=C.Trader(id)
 if not l and e then l=C.Speak(id,e.closed and 'Closed' or 'Greet',e.band) end
 return l
end
local REACT={Buy='Bought',Sell='Sold',Accept='Accepted',Decline='Declined',TurnIn='Done'}
C.HANDLERS={
 -- v0.10.78: a trader node was bought: her shop opens (sound and a line over the survivor); her mail
 -- arrives right after, its chime held back a moment so the two sounds do not overlap.
 Unlocked=function(a)
  local D=pda();local id=tostring(a.tr or '')
  C.mailHoldUntil=now()+1.4
  if D and D.Sound then D.Sound('TraderOpen') end
  local p=player();local s=T('TrOpened','Shop open')..': '..C.Business(id)
  if p and HaloTextHelper and HaloTextHelper.addTextWithArrow and HaloTextHelper.getColorGreen then pcall(HaloTextHelper.addTextWithArrow,p,s,true,HaloTextHelper.getColorGreen())
  elseif p and HaloTextHelper and HaloTextHelper.addText then pcall(HaloTextHelper.addText,p,s) end
 end,
 State=function(a)
  local s={money=tonumber(a.money) or 0,hours=tonumber(a.hours) or hours(),local0=hours(),at=now(),traders={},active=list(a.active),offers=list(a.offers)}
  if type(a.currency)=='table' then pcall(function() require('PRPGE_Currency').client=a.currency end) end   -- 1.0.9
 for _,e in ipairs(list(a.traders)) do e.sells=list(e.sells);e.buys=list(e.buys);e.board=list(e.board);s.traders[e.id]=e end
  -- The relationship band changed: she greets you differently.
  for id,e in pairs(s.traders) do local l=C.lines[id];if l and l.band~=e.band then C.lines[id]=nil end end
  C.state=s
 end,
 Result=function(a)
  local D=pda();local code=tostring(a.code or 'TrFailed')
  -- v0.10.60: talking says nothing on the status line (what she answers is enough).
  if a.op=='Talk' then return end
  C.status=T(code,code);C.statusOk=a.ok==true;C.statusAt=now();C.last={ok=a.ok==true,op=a.op,code=code,at=now(),mid=a.mid,reward=a.reward}
  local id=a.tr
  if not id and a.mid then for _,m in ipairs(C.AllOffers()) do if m.mid==a.mid then id=m.tr end end;for _,m in ipairs(C.BoardOffers()) do if m.mid==a.mid then id=m.tr end end;for _,m in ipairs(C.state and C.state.active or {}) do if m.mid==a.mid then id=m.tr end end end
  if id and TD.Active(id) then
   if a.op=='Extra' then C.Speak(id,a.ok and 'ExtraYes' or 'ExtraNo')
   elseif a.ok and REACT[a.op] then C.Speak(id,REACT[a.op]) end
  end
  -- v0.10.64: the transfer scene (bought: to your backpack; sold: back to her).
  if a.ok and (a.op=='Buy' or a.op=='Sell') and type(a.reward)=='table' and a.reward.item and D and D.Trade and D.UI and D.UI.instance then
   pcall(D.Trade,D.UI.instance,{mode=a.op=='Buy' and 'buy' or 'sell',tr=id,item=a.reward.item,qty=tonumber(a.reward.qty) or 1,money=tonumber(a.reward.money) or 0})
  end
  -- v0.10.100: a delivery job handed in: the same scene - your items travel to her, JOB COMPLETE!, the payment
  if a.ok and a.op=='TurnIn' and D and D.Trade and D.UI and D.UI.instance then
   local rw=type(a.reward)=='table' and a.reward or {};local item,qty,tr=rw.item,rw.qty,rw.tr
   if not item then for _,m in ipairs(C.state and C.state.active or {}) do if m.mid==a.mid and (m.kind=='deliver' or m.kind=='craft' or m.kind=='recover') then item,qty,tr=m.item,m.n,m.tr end end end
   if item then pcall(D.Trade,D.UI.instance,{mode='deliver',tr=tr or id,item=item,qty=tonumber(qty) or 1,money=tonumber(rw.money) or 0,mailed=rw.mailed==true}) end
  end
  if D and D.Sound then D.Sound(a.ok and (a.op=='Buy' and 'TradeBuy' or a.op=='Sell' and 'TradeSell' or a.op=='TurnIn' and 'MissionDone' or a.op=='Accept' and 'MissionAccept' or 'Key') or 'Deny') end
 end,
}
function C.OnServer(module,command,args)
 if module~=C.MODULE or type(args)~='table' then return end
 local h=C.HANDLERS[command];if h then local ok,err=pcall(h,args);if not ok then print('[PRPGE Traders] '..tostring(err)) end end
end
if Events and Events.OnServerCommand then Events.OnServerCommand.Add(C.OnServer) end
function C.Trader(id) return C.state and C.state.traders[id] or nil end
function C.AnyUnlocked() if not C.state then return false end;for _,e in pairs(C.state.traders) do if e.unlocked then return true end end;return false end
-- 1.0.9: the money in a trader's currency (her page), else the world's
function C.Money(tr) local e=tr and C.state and C.state.traders and C.state.traders[tr];if e and e.money then return e.money end;return C.state and C.state.money or 0 end
function C.CurrencyName(tr) local e=tr and C.state and C.state.traders and C.state.traders[tr];if e and e.cur then return C.ItemName(e.cur.item) end end
function C.Dollars(n) return '$'..tostring(math.floor(tonumber(n) or 0)) end
-- v0.10.60: the job offers that came by mail (Operations); the boards stay in Traders.
function C.AllOffers() return C.state and C.state.offers or {} end
function C.BoardOffers()
 local out={};if not C.state then return out end
 for _,id in ipairs(TD.ORDER) do local e=C.state.traders[id];for _,m in ipairs(e and e.board or {}) do out[#out+1]=m end end
 return out
end
-- In-game hours left for a countdown sent by the server (keeps running between syncs).
function C.Left(h)
 local s=C.state;if not s or not h then return 0 end
 return math.max(0,h-(hours()-(s.local0 or hours())))
end
function C.Duration(h)
 h=math.max(0,h or 0);local d=math.floor(h/24);local hh=math.floor(h%24);local mm=math.floor((h*60)%60)
 if d>0 then return string.format('%d %s %d %s',d,T('TrDayShort','d'),hh,T('TrHourShort','h')) end
 return string.format('%d %s %02d %s',hh,T('TrHourShort','h'),mm,T('TrMinShort','min'))
end
-- Item names and icons (cached; vanilla script lookups).
local names,icons={}, {}
function C.ItemName(t)
 if type(t)~='string' or t=='' then return '' end   -- 1.0.10: no item type (a gift with money only), no game lookup
 if names[t] then return names[t] end
 local n
 local lk=TD.LABEL and TD.LABEL[t];if lk then n=T(lk,nil);if n=='' or n==lk then n=nil end end   -- 1.0.12: the traders' own clear name
 if n then names[t]=n;return n end
 if getItemNameFromFullType then local ok,v=pcall(getItemNameFromFullType,t);if ok and type(v)=='string' and v~='' then n=v end end
 if not n and getScriptManager then local ok,v=pcall(function() return getScriptManager():FindItem(t):getDisplayName() end);if ok and v then n=tostring(v) end end
 n=n or tostring(t):gsub('^Base%.','');names[t]=n;return n
end
-- v0.10.62: items without an Icon line (e.g. the surgical mask: IconsForTexture, one icon
-- per colour) use their first IconsForTexture icon, else an instance's own texture.
local function iconTex(name)
 if not name or name=='' or name=='Question' then return nil end
 return getTexture('Item_'..tostring(name)) or getTexture('media/textures/Item_'..tostring(name)..'.png')
end
function C.ItemIcon(t)
 -- 1.0.10 (player report: an error every frame when claiming a gift): a gift with money only has no item type;
 -- asking the game for a nil item failed inside the pcall every frame and nil could not be cached
 if type(t)~='string' or t=='' then return nil end
 if icons[t]~=nil then return icons[t] or nil end
 local tex
 local si;if getScriptManager then local ok,v=pcall(function() return getScriptManager():FindItem(t) end);if ok then si=v end end
 if si then
  if si.getIcon then local ok,ic=pcall(si.getIcon,si);if ok then tex=iconTex(ic) end end
  if not tex and si.getIconsForTexture then
   local ok,l=pcall(si.getIconsForTexture,si)
   if ok and l and l.size and l:size()>0 then tex=iconTex(l:get(0)) end
  end
 end
 if not tex and instanceItem then
  local ok,it=pcall(instanceItem,t)
  if ok and it and it.getTex then local ok2,x=pcall(it.getTex,it);if ok2 then tex=x end end
 end
 icons[t]=tex or false;return tex
end
-- v0.10.79: game item icons are drawn crisp - at their own size times a whole number (at most twice),
-- never stretched past that, shape kept, centred in their box (32 px icons were stretched up to 110 px and
-- looked blurry and pixelated). The size is read once per texture.
local nat={}
function C.IconSize(tex)
 if nat[tex]~=nil then return nat[tex][1],nat[tex][2] end
 local w,h=32,32
 local ok,a,b=pcall(function() return tex:getWidthOrig(),tex:getHeightOrig() end)
 if ok and tonumber(a) and tonumber(b) and a>0 and b>0 then w,h=a,b end
 nat[tex]={w,h};return w,h
end
function C.IconFit(tex,box)
 local w,h=C.IconSize(tex);local m=math.max(w,h)
 local k=box>=m and math.max(1,math.min(2,math.floor(box/m))) or box/m
 return math.floor(w*k),math.floor(h*k)
end
function C.DrawIcon(ui,tex,x,y,box,a)
 local w,h=C.IconFit(tex,box);ui:drawTextureScaled(tex,math.floor(x+(box-w)/2),math.floor(y+(box-h)/2),w,h,a or 1,1,1,1);return w,h
end
-- Mission texts: title and story from the template, the objective from its kind.
function C.MissionTitle(m) return T('Mis_'..tostring(m.tid),tostring(m.tid)) end
function C.MissionStory(m) return T('Mis_'..tostring(m.tid)..'_D','') end
function C.MissionGoal(m)
 local n=tostring(m.n or 0)
 if m.kind=='kill' then return (T('MisGoalKill','Kill [N] zombies'):gsub('%[N%]',n)) end
 if m.kind=='survive' then return (T('MisGoalSurvive','Stay alive [N] hours'):gsub('%[N%]',n)) end
 local item=C.ItemName(m.item)
 local key=m.kind=='craft' and 'MisGoalCraft' or 'MisGoalDeliver'
 return (T(key,'Bring [N] x [ITEM]'):gsub('%[N%]',n):gsub('%[ITEM%]',item))
end
function C.TierName(tier) local t=TD.TIERS[tier or 3];return T('TrTier'..(t and t.key or 'Neutral'),t and t.key or '') end
function C.TraderName(id) local t=TD.Get(id);return t and t.name or tostring(id) end
function C.Business(id) return T('TrShop_'..tostring(id),tostring(id)) end
function C.ClassName(id) local ok,L=pcall(require,'PRPGE_Localization');if ok and L and L.Class then local ok2,v=pcall(L.Class,id);if ok2 and v then return v end end;return id end
function C.ReadyCount()
 local n=0;for _,m in ipairs(C.state and C.state.active or {}) do if (m.progress or 0)>=(m.n or 1) then n=n+1 end end;return n
end
if Events and Events.OnTick then
 local ticks=0
 local function first() ticks=ticks+1;if ticks>=360 and player() then Events.OnTick.Remove(first);C.Sync(true) end end
 Events.OnTick.Add(first)
end
-- v0.10.115: the background refresh only while the PDA is open (its pages refresh when they open)
local function pdaOpen() local ok,D=pcall(require,'PRPGE_PDA');return ok and type(D)=='table' and D.UI and D.UI.instance~=nil end
if Events and Events.EveryTenMinutes then Events.EveryTenMinutes.Add(function() if player() and pdaOpen() then C.Sync(true) end end) end
PRPGE_TradersClient=C
return C
