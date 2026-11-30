-- v0.10.53: SURVIVOR.NET mail, client side. Keeps the local copy of the mailbox
-- the server sends (inbox, sent, contacts, block list) and asks the server for
-- every change; nothing is decided here. New mail arrives in real time.
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
local M={MODULE='PRPGEMail',inbox={},sent={},contacts={},blocked={},synced=false,status=nil,statusAt=-100,statusOk=true,now=0,me=''}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function now() return (getTimestampMs and getTimestampMs() or 0)/1000 end
local function player() return getSpecificPlayer and getSpecificPlayer(0) or nil end
local function T(key,fallback)
 local ok,s=pcall(getText,'UI_PRPGE_'..key);if ok and type(s)=='string' and s~='UI_PRPGE_'..key then return s end;return fallback
end
local function pda() local ok,D=pcall(require,'PRPGE_PDA');return ok and type(D)=='table' and D or nil end
function M.Single() return single() end
function M.Ask(command,args)
 local p=player();if not p then return false end
 if single() then return PRPGE_SP_Mail and PRPGE_SP_Mail(p,command,args or {}) or false end
 if sendClientCommand then sendClientCommand(p,M.MODULE,command,args or {});return true end
 return false
end
local lastSync=-100
function M.Sync(force)
 local t=now();if not force and t-lastSync<3 then return false end
 lastSync=t;M.Ask('StorySync',{});return M.Ask('Sync',{})   -- v0.10.104: the survivor missions too
end
function M.SetStatus(text,ok) M.status=text;M.statusOk=ok~=false;M.statusAt=now() end
-- Kahlua tables from the server: copy into plain arrays.
local function list(v)
 local out={}
 if type(v)=='table' then
  local n=#v
  for i=1,n do if type(v[i])=='table' then out[#out+1]=v[i] end end
 end
 return out
end
-- v0.10.72: world settings (mail off: nothing; traders off: their mails hidden).
local function cfg(key) local ok,v=pcall(function() return require('PRPGE_Settings').Get(key) end);return not ok or v~=false end
function M.Enabled() return cfg('MailEnabled') end
function M.Shown(m) return type(m)=='table' and (m.sys~='Trader' or cfg('TradersEnabled')) end
-- Survivor PDA 1.0.4: reused until a later frame (at most 10 times a second): the HUD and the side button asked every frame
local unreadAt,unreadBox,unreadN=nil,nil,0
function M.Unread()
 local t=getTimestampMs and getTimestampMs() or nil
 if t and unreadAt and unreadBox==M.inbox and t>unreadAt and t-unreadAt<100 then return unreadN end
 local n=0
 if M.Enabled() then for _,m in ipairs(M.inbox) do if not m.r and M.Shown(m) then n=n+1 end end end
 unreadAt,unreadBox,unreadN=t,M.inbox,n
 return n
end
function M.IsBlocked(u) for _,b in ipairs(M.blocked) do if b==u then return true end end;return false end
function M.Online(u) for _,c in ipairs(M.contacts) do if c.u==u then return c.on==true end end;return false end
function M.NameOf(u) for _,c in ipairs(M.contacts) do if c.u==u then return c.n end end;return u end
-- Network mails carry a key: their text is in the player's language.
-- v0.10.57: trader mail (sys 'Trader'): texts per trader and event, with fields.
local function fill(s,m)
 local item=m.item and ((PRPGE_TradersClient and PRPGE_TradersClient.ItemName(m.item)) or tostring(m.item)) or ''
 local mission=m.mission and T('Mis_'..tostring(m.mission),'') or ''
 -- v0.10.63: the job title in quotes, so it reads right inside any sentence ("...para Unas tijeras").
 if mission~='' then local q=T('TrMisQuote','"[T]"');local i=q:find('[T]',1,true);if i then mission=q:sub(1,i-1)..mission..q:sub(i+3) end end
 -- v0.10.64: no job to name (older mails): "that job", never a gap ("Dejaste . ...").
 if mission=='' then mission=T('TrMisNone','that job') end
 local about=m.about and PRPGE_TradersData and PRPGE_TradersData.Get(m.about) and PRPGE_TradersData.Get(m.about).name or ''
 s=s:gsub('%[NAME%]',tostring(m.fn or '')):gsub('%[ITEM%]',item):gsub('%[MONEY%]','$'..tostring(m.money or 0)):gsub('%[MISSION%]',mission):gsub('%[ABOUT%]',about)
 return s
end
function M.TraderText(m,part)
 local tr=tostring(m.tr)
 -- v0.10.58: per relationship band (mails from v0.10.57 have none: their old texts).
 if m.band then
  local key=m.ev=='Ambient' and ('TrMail_'..tr..'_'..tostring(m.cat)..'_'..tostring(m.band)..'_'..tostring(m.n or 1)) or ('TrMail_'..tr..'_'..tostring(m.ev)..'_'..tostring(m.band)..((tonumber(m.n) or 1)>1 and ('_'..tostring(m.n)) or ''))
  return fill(T(key..'_'..part,T('TrMail_'..tr..'_'..tostring(m.ev)..'_2_'..part,'...')),m)
 end
 return fill(T('TrMail_'..tr..'_'..tostring(m.ev)..'_'..part,T('TrMail_Any_'..tostring(m.ev)..'_'..part,'...')),m)
end
-- v0.10.58: mail from a random survivor (not a player): texts by key in the player's language.
function M.SurvivorText(m,part,fallback) return T('Surv_'..tostring(m.sv)..'_'..part,fallback or '...') end
-- Hacked / corrupted mails flicker: a few letters change to symbols, a little differently
-- every fraction of a second (same text, same moment = same result).
local NOISE={'#','%','@','&','0','1','/','\\','_','?','!','$'}
function M.Glitch(s,seed)
 s=tostring(s or '');local t=math.floor(((getTimestampMs and getTimestampMs() or 0)/180))
 local out={};local n=#s
 for i=1,n do
  local c=s:sub(i,i);local h=(i*7919+t*104729+(seed or 0)*31)%97
  if c~=' ' and h<6 then c=NOISE[h%#NOISE+1] end;out[i]=c
 end
 return table.concat(out)
end
-- v0.10.104 (WIP): survivor main missions (PRPGE_StoryServer): mails answered with one of three replies.
M.story={}
local function SD() local ok,D=pcall(require,'PRPGE_StoryData');return ok and type(D)=='table' and D or nil end
function M.StoryTitle(st) return T('Story_'..tostring(st)..'_Title',tostring(st)) end
-- Survivor PDA 1.0.5: a mission's own fields ([FROM], [GROUP], [REAL]: a trick's fake sender, its mask, the real crew)
local function plain(s) return (tostring(s or ''):gsub('%%','%%%%')) end
function M.StoryVars(st) for i=#M.story,1,-1 do local x=M.story[i];if x.st==st and type(x.vars)=='table' then return x.vars end end end
local function vars(st,s)
 local v=M.StoryVars(st);if not v then return s end
 return (s:gsub('%[FROM%]',plain(v.from)):gsub('%[GROUP%]',plain(v.group)):gsub('%[REAL%]',plain(v.real)))
end
function M.StoryFrom(st) local v=M.StoryVars(st);if v and v.from then return tostring(v.from) end;return T('Story_'..tostring(st)..'_F',T('MailUnknownSender','Unknown')) end
function M.StoryText(st,step,part) return vars(st,T('Story_'..tostring(st)..'_'..tostring(step)..'_'..part,'...')) end
-- Survivor PDA 1.0.5: mail from the people of Project A-Life (kind, group, variant; names from that mod)
function M.ALifeText(m,part)
 local g=(m.k=='intro' or m.k=='news') and ('_'..tostring(m.g)) or ''
 local s=T('AL_'..tostring(m.k)..g..'_'..tostring(m.n)..'_'..part,'...')
 return (s:gsub('%[NAME%]',plain(m.fn)):gsub('%[GROUP%]',plain(m.fac)):gsub('%[DEAD%]',plain(m.dn)):gsub('%[OTHER%]',plain(m.of)))
end
function M.ALifeFrom(m) return tostring(m.fn or '?')..' ('..tostring(m.fac or '?')..')' end
-- A-LIFE CONTRACTS mail (sys 'ALifeJob', PRPGE_ALifeJobsServer): the event, the kind of job, the names from A-Life
function M.JobText(m,part)
 local ev,kind=tostring(m.ev or ''),tostring(m.jk or '')
 local s=T('ALJ_'..ev..'_'..kind..'_'..part,'')
 if s=='' then s=T('ALJ_'..ev..'_'..part,'...') end
 local TCl=PRPGE_TradersClient
 local tp=m.tplace;if m.site then tp=T('ALJ_site_'..m.site,m.site)..', '..tostring(m.stown or '') elseif m.jk=='supply' and m.stown then tp=T('ALJ_site_none','Houses and shops')..', '..tostring(m.stown) end
 local v={NAME=m.fn,GROUP=m.fac,PLACE=m.place,TARGET=m.tn,TGROUP=m.tf,TPLACE=tp,ITEM=(m.item and TCl and TCl.ItemName and TCl.ItemName(m.item)) or m.item,N=m.n,MONEY='$'..tostring(m.money or 0)}
 local okX,X=pcall(require,'PRPGE_ALifeSex')
 if okX and type(X)=='table' then v._N=m.gf;v._T=m.tfm;v._P=X.Player();return X.Fill(s,v) end
 for k,x in pairs(v) do s=s:gsub('%['..k..'%]',function() return tostring(x or '?') end) end
 return s
end
function M.JobFrom(m) return tostring(m.fn or '?')..' ('..tostring(m.fac or '?')..')' end
-- the A-Life faction missions (demands, help requests, tricks posing as help): Operations > FACTION AFFAIRS
function M.IsFaction(x) return tostring(x and x.st or ''):sub(1,6)=='alife_' end
local GOOD={truce=true,grateful=true}
-- what the PDA shows of one: the tag, the faction, its standing (A-Life's, kept by the server) and what the answer did
function M.FactionInfo(x)
 if not M.IsFaction(x) then return nil end
 local v=type(x.vars)=='table' and x.vars or {}
 local kind=v.kind=='demand' and T('ALKindDemand','DEMAND') or T('ALKindHelp','REQUEST FOR HELP')
 local fi={tag=T('OpTabFactions','FACTION AFFAIRS')..'  //  '..kind,group=tostring(v.group or '?'),out={}}
 if v.rel then fi.rel=T('ALSt_'..tostring(v.rel),tostring(v.rel)) end
 for part in tostring(v.o or ''):gmatch('[^+]+') do fi.out[#fi.out+1]={(T('ALOut_'..part,part):gsub('%[GROUP%]',plain(v.group))),GOOD[part]==true} end
 return fi
end
function M.StoryStep(st,step) local D=SD();local s=D and D.STORIES[st];return s and s.steps[step] or nil end
-- v0.10.107: urgency belongs to each mail (step crit); a calm mission can turn critical and the other way round
function M.StoryCritical(st,step) local d=step and M.StoryStep(st,step);return d~=nil and d.crit==true end
-- the time left to answer, in minutes or hours
function M.LeftText(n)
 n=math.max(0,math.floor(tonumber(n) or 0))
 if n>=120 then return (T('MisHours','[H] h'):gsub('%[H%]',tostring(math.floor(n/60+.5)))) end
 return (T('MisMinutes','[N] min'):gsub('%[N%]',tostring(n)))
end
function M.Mission(mid) for _,x in ipairs(M.story) do if x.mid==mid then return x end end end
-- newest first; state 'active', 'done' or 'failed'
function M.Missions(state,fac) local out={};for i=#M.story,1,-1 do local x=M.story[i];if x.state==state and (fac==nil or M.IsFaction(x)==fac) then out[#out+1]=x end end;return out end   -- 1.0.5: fac true/false = only / no faction missions
function M.GameHours() local ok,h=pcall(function() return getGameTime():getWorldAgeHours() end);return ok and tonumber(h) or M.now or 0 end
-- in-game minutes left to answer (nil when no answer is awaited)
function M.MinutesLeft(x) if not x or x.state~='active' or x.waiting or not x.due then return nil end;return math.max(0,math.floor((x.due-M.GameHours())*60+.5)) end
-- v0.10.105: 'critical' while a critical mission waits for your answer (red), 'active' while any is in progress
-- (light blue), nil otherwise.
function M.MissionAlert(fac)   -- 1.0.5: fac as in M.Missions
 local any=nil
 for _,x in ipairs(M.story) do
  if x.state=='active' and (fac==nil or M.IsFaction(x)==fac) then any='active';if M.MinutesLeft(x) and M.StoryCritical(x.st,x.step) then return 'critical' end end
 end
 return any
end
-- v0.10.106: a request for an item (deliver step, waiting for your answer): what it asks for, and do you carry it.
function M.DeliveryNeed(x)
 if not x or x.state~='active' or x.waiting or not M.MinutesLeft(x) then return nil end
 local d=M.StoryStep(x.st,x.step);if d and d.deliver and d.need and d.need[1] then return d.need[1],d end
 return nil
end
-- v0.10.110: the currency counts in dollars (bills + $100 bundles), as the server takes it
function M.IsMoney(t) local TDd=PRPGE_TradersData;return TDd~=nil and t==TDd.CURRENCY end
-- Survivor PDA 1.0.4f: tag = any item with that ItemTag (a mission's "any book"), alt = other item types that are the
-- same thing (any Gold Ring); kept half a second (asked every frame)
local anyAt,anyKey,anyN=nil,nil,nil
function M.ItemCount(t,tag,alt)
 local p=player();if not p then return nil end
 if tag or alt then
  local now=getTimestampMs and getTimestampMs() or 0;local key=tostring(t)..'|'..tostring(tag)
  if anyKey==key and anyAt and now>=anyAt and now-anyAt<500 then return anyN end
  local ok,n=pcall(function()
   local inv=p:getInventory()
   if tag then return inv:getAllTagRecurse(ItemTag[tag],ArrayList.new()):size() end
   local c=inv:getCountTypeRecurse(t);for _,x in ipairs(alt) do c=c+inv:getCountTypeRecurse(x) end;return c
  end)
  anyAt,anyKey,anyN=now,key,ok and tonumber(n) or nil;return anyN
 end
 if M.IsMoney(t) and PRPGE_Currency and not PRPGE_Currency.IsDefault(PRPGE_Currency.Spec(nil)) then   -- 1.0.9: the world's currency
  local ok,n=pcall(PRPGE_Currency.Value,p,PRPGE_Currency.Spec(nil));return ok and n or 0
 end
 if M.IsMoney(t) then
  local TDd=PRPGE_TradersData
  local ok,n=pcall(function() local inv=p:getInventory();return inv:getCountTypeRecurse(TDd.CURRENCY)+inv:getCountTypeRecurse(TDd.BUNDLE)*(TDd.BUNDLE_VALUE or 100) end)
  return ok and tonumber(n) or nil
 end
 -- Survivor PDA 1.0.5: the look-alikes of a T.SAME group count too (the server takes them: Guns of Marz ammo...)
 local TDd=PRPGE_TradersData;local g=TDd and TDd.SameOf and TDd.SameOf(t)
 local ok,n=pcall(function() local inv=p:getInventory();if not g then return inv:getCountTypeRecurse(t) end;local c=0;for _,x in ipairs(g) do c=c+inv:getCountTypeRecurse(x) end;return c end)
 return ok and tonumber(n) or nil
end
-- the server decides (favourites and equipped items do not count); unknown counts as carried
function M.HaveItems(need) for _,g in ipairs(need or {}) do local n=M.ItemCount(g.t,g.tag,g.alt);if n~=nil and n<(tonumber(g.n) or 1) then return false end end;return true end
function M.ItemText(need)
 local TCl=PRPGE_TradersClient;local out={}
 for _,g in ipairs(need or {}) do
  local name=g.tag and T('MisAny_'..g.tag,nil) or (TCl and TCl.ItemName and TCl.ItemName(g.t)) or tostring(g.t)   -- 1.0.4f: "Any book"
  out[#out+1]=M.IsMoney(g.t) and ('$'..tostring(g.n)) or (name..' x'..tostring(g.n))
 end
 return table.concat(out,', ')
end
-- the PACKAGE SENT scene for a delivery (money: the dollars, under a bundle)
function M.TradeInfo(need,who)
 local g=need and need[1];if not g then return nil end
 if M.IsMoney(g.t) then local TDd=PRPGE_TradersData;return {mode='survivor',item=TDd and TDd.BUNDLE or g.t,qty=1,name='$'..tostring(g.n),from=who} end
 return {mode='survivor',item=g.t,qty=g.n,from=who}
end
function M.MailFor(x) for _,m in ipairs(M.inbox) do if x and m.id==x.mail then return m end end end
-- trade = the transfer scene played once the server took the items
function M.StoryAnswer(m,c,trade)
 local x=m and M.Mission(m.mid);if not x or x.state~='active' or x.step~=m.step or x.waiting then return false end
 M.storyPending={mid=m.mid,step=m.step,c=c,at=now(),trade=trade}
 return M.Ask('StoryAnswer',{mid=m.mid,step=m.step,c=c})
end
-- the admin's events (XP event, Mystery Box hunt: start and end) and presents; one of three texts each (m.v)
local EVENT_S={XPBoost={'BoostMailS','SURVIVOR.NET: Zombie kill party active!'},XPBoostEnd={'BoostMailEndS','SURVIVOR.NET: The party is over'},
 BoxHunt={'HuntMailS','SURVIVOR.NET: Box hunt is on!'},BoxHuntEnd={'HuntMailEndS','SURVIVOR.NET: The hunt is over'},Present={'PresentS','SURVIVOR.NET: A present for you!'}}
local function ev() local ok,B=pcall(require,'PRPGE_XPBoostClient');if ok and type(B)=='table' then return B end end
local function vv(m) return math.max(1,math.min(3,tonumber(m.v) or 1)) end
function M.EventSubject(m) local e=EVENT_S[m.sys];if e then return T(e[1]..vv(m),e[2]) end end
function M.EventBody(m)
 if not EVENT_S[m.sys] then return nil end
 local B=ev();local v=vv(m)
 local function fm(x) return B and B.FmtMult(x) or tostring(x) end
 if m.sys=='XPBoost' then
  local s=string.format(T('BoostMailB'..v,'For the next %s every XP reward counts x%s.'),B and B.Duration(m.mins) or tostring(m.mins),fm(m.mult))
  if B and B.Active() and B.state.id==m.bid then return s..'\n\n'..string.format(T('BoostMailLeft','Time left: %s'),B.Clock(B.Remaining())) end
  return s..'\n\n'..T('BoostMailOver','This party is over - XP is back to normal.')
 elseif m.sys=='XPBoostEnd' then return string.format(T('BoostMailEndB'..v,'The XP event x%s is over.'),fm(m.mult))
 elseif m.sys=='BoxHunt' then
  local s=string.format(T('HuntMailB'..v,'Every kill can drop a Mystery Box (%s) for %s.'),fm(m.chance)..'%',B and B.Duration(m.mins) or tostring(m.mins))
  if B and B.HuntActive() and B.hunt.id==m.bid then return s..'\n\n'..string.format(T('BoostMailLeft','Time left: %s'),B.Clock(B.HuntRemaining())) end
  return s..'\n\n'..T('HuntMailOver','This hunt is over.')
 elseif m.sys=='BoxHuntEnd' then return string.format(T('HuntMailEndB'..v,'The Mystery Box hunt (%s per kill) is over.'),fm(m.chance)..'%')
 elseif m.sys=='Present' then
  local s=T('PresentB'..v,'The admins sent you a present. Claim it below.')
  local note=tostring(m.note or '');if note~='' then s=s..'\n\n'..string.format(T('PresentNote','A note from the admins: %s'),note) end
  return s
 end
end
-- 1.0.9: the SURVIVOR.NET BANK's mails (stop loss / take profit sold, a big move in a day, a crash, a gift); kind m.k
local BANK_ARGS={lbuy={'biz','n','price','money'},lsell={'biz','n','price','money'},lfail={'biz','n','price'},stop={'biz','n','price','money'},take={'biz','n','price','money'},fall={'biz','pct','price','n'},rise={'biz','pct','price','n'},crash={'biz','pct'},wheel={'money'},gift={'from','box','note'},tin={'from','money','note'},rq={'from','money','note'},rqno={'from','money'}}
function M.BankText(m,part)
 local TCl=PRPGE_TradersClient;local k=BANK_ARGS[m.k] and m.k or 'fall'
 local v={biz=(TCl and TCl.Business and TCl.Business(tostring(m.co))) or tostring(m.co),n=tostring(math.floor(tonumber(m.n) or 0)),
  price=string.format('$%.2f',tonumber(m.price) or 0),money='$'..tostring(math.floor(tonumber(m.money) or 0)),pct=tostring(math.floor(tonumber(m.pct) or 0))..'%',
  from=tostring(m.fn or m.by or '?'),
  box=(m.box and m.box~='' and tostring(m.box)) or (TCl and TCl.ItemName and type(m.gift)=='table' and m.gift[1] and TCl.ItemName(m.gift[1].t)) or 'Mystery Box',
  note=(m.note and m.note~='' and ('"'..tostring(m.note)..'"')) or T('BankGiftNoMsg','(no message)')}
 local s=T('BankMail_'..k..'_'..part,k);local a={};for i,n in ipairs(part=='S' and ((k=='gift' or k=='tin' or k=='rq' or k=='rqno') and {'from'} or {'biz'}) or BANK_ARGS[k]) do a[i]=v[n] end
 local ok,out=pcall(string.format,s,a[1],a[2],a[3],a[4]);return ok and out or s
end
function M.Subject(m)
 if m.sys=='Story' then local s=M.StoryText(m.st,m.step,'S');return m.fx=='glitch' and M.Glitch(s,tonumber(m.id) or 0) or s end
 if m.sys=='StoryReply' then return 'RE: '..M.StoryText(m.st,m.step,'S') end
 if m.sys=='Trader' then return M.TraderText(m,'S') end
 if m.sys=='Survivor' then local s=M.SurvivorText(m,'S');return m.fx=='glitch' and M.Glitch(s,tonumber(m.id) or 0) or s end
 if m.sys=='ALife' then return M.ALifeText(m,'S') end   -- 1.0.5
 if m.sys=='ALifeJob' then return M.JobText(m,'S') end   -- A-Life contracts
 if m.sys=='Welcome' then return T('MailWelcomeSubject','Welcome to SURVIVOR.NET mail') end
 if m.sys=='Bank' then return M.BankText(m,'S') end   -- 1.0.9
 local es=M.EventSubject(m);if es then return es end   -- the admin's events and presents
 if m.sys=='BoxSorry' then return T('MailBoxSorryS'..math.max(1,math.min(3,tonumber(m.v) or 1)),'A box for your trouble') end   -- v0.10.97
 local s=tostring(m.s or '');if s=='' then return T('MailNoSubject','(no subject)') end;return s
end
function M.Body(m)
 if m.sys=='Story' then return M.StoryText(m.st,m.step,'B') end
 -- v0.10.105: your answer as a real mail: the reply, your name, the original message quoted below
 if m.sys=='StoryReply' then
  return M.StoryText(m.st,m.step,'R'..tostring(m.c))..'\n\n-- '..tostring(m.fn or '')..'\n\n----- '..T('MisQuote','Original message')..' -----\n'
   ..T('MailFrom','From')..': '..M.StoryFrom(m.st)..'\n'..T('MailSubject','Subject')..': '..M.StoryText(m.st,m.step,'S')..'\n\n'..M.StoryText(m.st,m.step,'B')
 end
 if m.sys=='Trader' then return M.TraderText(m,'B') end
 if m.sys=='Survivor' then return M.SurvivorText(m,'B') end
 if m.sys=='ALife' then return M.ALifeText(m,'B') end   -- 1.0.5
 if m.sys=='ALifeJob' then return M.JobText(m,'B') end
 if m.sys=='Bank' then return M.BankText(m,'B') end   -- 1.0.9
 local eb=M.EventBody(m);if eb then return eb end   -- the admin's events and presents
 if m.sys=='BoxSorry' then return T('MailBoxSorryB'..math.max(1,math.min(3,tonumber(m.v) or 1)),'Here is a Mystery Box for your trouble.') end   -- v0.10.97
 if m.sys=='Welcome' then return T('MailWelcomeBody','Your PDA can now send and receive mail. Pick a survivor in CONTACTS to write to them. Mail to a survivor who is away waits in their inbox.') end
 return tostring(m.b or '')
end
function M.From(m)
 if m.sys=='Story' then local s=M.StoryFrom(m.st);return m.fx=='glitch' and M.Glitch(s,(tonumber(m.id) or 0)+7) or s end
 if m.sys=='StoryReply' then return tostring(m.fn or '?') end
 if m.sys=='Trader' then return tostring(m.fn or '?') end
 if m.sys=='Survivor' then local s=M.SurvivorText(m,'F',T('MailUnknownSender','Unknown'));return m.fx=='glitch' and M.Glitch(s,(tonumber(m.id) or 0)+7) or s end
 if m.sys=='ALife' then return M.ALifeFrom(m) end   -- 1.0.5
 if m.sys=='ALifeJob' then return M.JobFrom(m) end
 return m.sys and 'SURVIVOR.NET' or tostring(m.fn or m.f or '?')
end
-- The glyph of a network mail in the list (survivor mails by kind).
function M.Glyph(m)
 if m.sys=='Story' then return 'Contract' end
 if m.sys=='Survivor' then return m.fx=='glitch' and 'Danger' or m.fx=='radio' and 'Radar' or 'Survived' end
 if m.sys=='Trader' then return 'Trader' end
 if m.sys=='XPBoost' or m.sys=='XPBoostEnd' then return 'XP' end
 if m.sys=='Bank' then return m.k=='gift' and 'Parcel' or 'Chart' end   -- 1.0.9
 if m.sys=='BoxHunt' or m.sys=='BoxHuntEnd' or m.sys=='Present' then return 'Parcel' end
 if m.sys=='ALifeJob' then return (m.ev=='paid' and 'Coin') or (tostring(m.ev or ''):find('^fail') and 'Danger') or 'Contract' end
 if m.sys=='ALife' then return (m.k=='warn' and 'Radar') or ((m.k=='blame' or m.k=='threat') and 'Danger') or 'Survived' end   -- 1.0.5
 return m.sys and 'Server' or nil
end
-- In-game date of a mail: "Day 12  14:05".
function M.When(m)
 local h=tonumber(m.h) or 0;local day=math.floor(h/24)+1;local hr=math.floor(h%24);local mn=math.floor((h*60)%60)
 return string.format('%s %d  %02d:%02d',T('MailDay','Day'),day,hr,mn)
end
function M.MarkRead(m)
 if m and not m.r then m.r=true;M.Ask('Read',{id=m.id}) end
end
function M.Send(to,subject,body,gift) M.SetStatus(T('MailSending','Sending...'),true);return M.Ask('Send',{to=to,s=subject,b=body,gift=gift}) end   -- v0.10.88: gift
-- v0.10.54: by exact character name (external mail, not a contact).
function M.SendByName(name,subject,body) M.SetStatus(T('MailSending','Sending...'),true);return M.Ask('Send',{name=name,s=subject,b=body}) end
function M.Announce(subject,body) M.SetStatus(T('MailSending','Sending...'),true);return M.Ask('Announce',{s=subject,b=body}) end
function M.Delete(m,box) if m then M.Ask('Delete',{id=m.id,box=box}) end end
function M.Block(u,on) return M.Ask('Block',{u=u,on=on~=false}) end
-- v0.10.88: pinned mails stay at the top (never trimmed, up to 20 per folder); a whole folder at once
-- (pinned ones stay); every received mail read.
M.PINS=20
local function folder(box) return box=='sent' and M.sent or M.inbox end
function M.Pins(box) local n=0;for _,m in ipairs(folder(box)) do if m.pin and M.Shown(m) then n=n+1 end end;return n end
-- v0.10.88: gifts (items, money, discount vouchers) attached to a mail; each claimed once.
function M.HasGift(m) return type(m)=='table' and type(m.gift)=='table' and #m.gift>0 and not m.claimed end
function M.Gifts() local n=0;for _,m in ipairs(M.inbox) do if M.HasGift(m) and M.Shown(m) then n=n+1 end end;return n end
-- v0.10.105: the mails of a survivor mission in progress (received and your answers) cannot be deleted.
function M.Locked(m)
 if type(m)~='table' or not m.mid or (m.sys~='Story' and m.sys~='StoryReply') then return false end
 local x=M.Mission and M.Mission(m.mid);return x~=nil and x.state=='active'
end
function M.Deletable(box) local n=0;for _,m in ipairs(folder(box)) do if not m.pin and not M.HasGift(m) and not M.Locked(m) and M.Shown(m) then n=n+1 end end;return n end
local function rep(s,key,val) local i,j=s:find(key,1,true);if i then return s:sub(1,i-1)..val..s:sub(j+1) end;return s end
local function trName(id) local TDd=PRPGE_TradersData;local t=TDd and TDd.Get and TDd.Get(id);return t and t.name or tostring(id or '') end
local function itemName(t) local TCl=PRPGE_TradersClient;return TCl and TCl.ItemName and TCl.ItemName(t) or tostring(t) end
function M.Hours(h) h=math.floor(tonumber(h) or 0);if h>=24 and h%24==0 then return tostring(h/24)..' '..T('TrDayShort','d') end;return tostring(h)..' '..T('TrHourShort','h') end
-- 1.0.12 (user): a mail paying a finished job (a trader's thanks, an A-Life contract's pay): its attachment is a REWARD
function M.IsPay(m) return type(m)=='table' and ((m.sys=='Trader' and m.ev=='Thanks') or (m.sys=='ALifeJob' and m.ev=='paid')) end
-- One line per thing: {t=item type or nil, text=...}; the money of a gift as one line.
function M.GiftLines(gift)
 local out,money={},0;local TDd=PRPGE_TradersData
 for _,g in ipairs(type(gift)=='table' and gift or {}) do
  if g.v then out[#out+1]={voucher=true,text=rep(rep(rep(T('MailVoucherLine','[PCT] off at [NAME] for [HOURS]'),'[PCT]',tostring(math.floor((tonumber(g.pct) or 0)*100+.5))..'%'),'[NAME]',trName(g.tr)),'[HOURS]',M.Hours(g.h))}
  elseif TDd and g.t==TDd.CURRENCY then money=money+(tonumber(g.n) or 0)
  elseif TDd and g.t==TDd.BUNDLE then money=money+(tonumber(g.n) or 0)*(TDd.BUNDLE_VALUE or 100)
  else out[#out+1]={t=g.t,n=tonumber(g.n) or 1,text=itemName(g.t)..((tonumber(g.n) or 1)>1 and ('  x'..tostring(g.n)) or '')} end
 end
 if money>0 then table.insert(out,1,{t=TDd and TDd.BUNDLE or 'Base.MoneyBundle',money=money,text='$'..tostring(money)}) end
 return out,money
end
function M.Claim(m) if M.HasGift(m) then return M.Ask('Claim',{ids={m.id}}) end;return false end
-- 1.0.12 (Workshop request): every attachment still to claim in the inbox, in one command
M.CLAIM_MAX=200
function M.Rewards() local n=0;for _,m in ipairs(M.inbox) do if M.HasGift(m) then n=n+1 end end;return n end
function M.ClaimAll()
 local ids={};for _,m in ipairs(M.inbox) do if M.HasGift(m) and #ids<M.CLAIM_MAX then ids[#ids+1]=m.id end end
 if #ids==0 then return false end
 return M.Ask('Claim',{ids=ids})
end
function M.Pin(m,box,on)
 if not m then return false end
 if on and not m.pin and M.Pins(box)>=M.PINS then M.SetStatus(T('MailRPinFull','You can pin up to 20 mails.'),false);return false end
 m.pin=on and true or nil;return M.Ask('Pin',{id=m.id,box=box=='sent' and 'sent' or 'inbox',on=on==true})
end
function M.DeleteAll(box)
 local keep={};for _,m in ipairs(folder(box)) do if m.pin or M.HasGift(m) or M.Locked(m) or not M.Shown(m) then keep[#keep+1]=m end end
 if box=='sent' then M.sent=keep else M.inbox=keep end
 return M.Ask('DeleteAll',{box=box=='sent' and 'sent' or 'inbox'})
end
function M.ReadAll() for _,m in ipairs(M.inbox) do m.r=true end;return M.Ask('ReadAll',{}) end
-- v0.10.54: contact book (added face to face, accepted by the other survivor).
M.requests={};M.nearby={};M.nearbyAt=-100
local lastPresence=-100
function M.Presence(force)
 local t=now();if not force and t-lastPresence<5 then return false end
 lastPresence=t;return M.Ask('Presence',{})
end
local lastScan=-100
function M.Scan(force)
 local t=now();if not force and t-lastScan<2 then return false end
 lastScan=t;M.scanAt=t;return M.Ask('Nearby',{})
end
function M.RequestContact(u)
 for _,n in ipairs(M.nearby) do if n.u==u then n.sent=true end end
 return M.Ask('Request',{u=u})
end
function M.dropRequest(u) for i,r in ipairs(M.requests) do if r.u==u then table.remove(M.requests,i);return end end end
function M.Answer(u,accept)
 M.dropRequest(u)
 if PRPGE_ContactAlert and PRPGE_ContactAlert.Drop then pcall(PRPGE_ContactAlert.Drop,u) end
 return M.Ask('Answer',{u=u,accept=accept==true})
end
function M.RemoveContact(u) return M.Ask('Remove',{u=u}) end
function M.IsContact(u) for _,c in ipairs(M.contacts) do if c.u==u then return true end end;return false end
function M.Request(u) for _,r in ipairs(M.requests) do if r.u==u then return r end end end
function M.Contact(u) for _,c in ipairs(M.contacts) do if c.u==u then return c end end end
local function removeId(t,id) for i,m in ipairs(t) do if m.id==id then table.remove(t,i);return end end end
local function notice(m)
 -- v0.10.55: no PDA carried (immersive): the mail waits silently in the inbox.
 if PRPGE_PDAMode and not PRPGE_PDAMode.Available(player()) then return end
 -- v0.10.78: right after a trader opens her shop, the mail chime waits for the shop sound to finish.
 local D=pda();local TCl=PRPGE_TradersClient;local wait=TCl and TCl.mailHoldUntil and TCl.mailHoldUntil-((getTimestampMs and getTimestampMs() or 0)/1000) or 0
 if D and D.Sound then
  if wait>0 and Events and Events.OnTick then
   local at=(getTimestampMs and getTimestampMs() or 0)/1000+wait
   local function later() if (getTimestampMs and getTimestampMs() or 0)/1000>=at then Events.OnTick.Remove(later);D.Sound('MailIn') end end
   Events.OnTick.Add(later)
  else D.Sound('MailIn') end
 end
 local p=player();local text=T('MailNew','New mail')..': '..M.From(m)
 if p and HaloTextHelper and HaloTextHelper.addText then pcall(HaloTextHelper.addText,p,text) end
end
local function mission(v) v.log=list(v.log);return v end
local function upsert(v) for i,x in ipairs(M.story) do if x.mid==v.mid then M.story[i]=v;return end end;M.story[#M.story+1]=v end
M.HANDLERS={
 Story=function(a) local l=list(a.list);for i,v in ipairs(l) do l[i]=mission(v) end;M.story=l;M.storySynced=true end,
 StoryUpd=function(a)
  if type(a.m)=='table' then upsert(mission(a.m)) end
  if a.mail and a.ans then for _,m in ipairs(M.inbox) do if m.id==tonumber(a.mail) then m.ans=tonumber(a.ans);m.r=true end end end
  -- v0.10.106: an item sent: the package leaves (the PDA's transfer scene)
  local pd=M.storyPending
  if pd and pd.trade and a.ans and tonumber(a.ans)==pd.c then local D=pda();if D and D.Trade and D.UI and D.UI.instance then pcall(D.Trade,D.UI.instance,pd.trade) end end
  M.storyPending=nil
 end,
 Box=function(a)
  M.inbox=list(a.inbox);M.sent=list(a.sent);M.contacts=list(a.contacts);M.now=tonumber(a.now) or 0;M.me=tostring(a.me or '')
  M.blocked={};if type(a.blocked)=='table' then for i=1,#a.blocked do M.blocked[#M.blocked+1]=tostring(a.blocked[i]) end end
  -- v0.10.54: requests waiting for an answer (also those received while away).
  if type(a.requests)=='table' then
   M.requests=list(a.requests)
   if PRPGE_ContactAlert and PRPGE_ContactAlert.Push then for _,r in ipairs(M.requests) do pcall(PRPGE_ContactAlert.Push,r.u) end end
  end
  M.synced=true
 end,
 New=function(a) if type(a.m)=='table' then removeId(M.inbox,a.m.id);M.inbox[#M.inbox+1]=a.m;notice(a.m) end end,
 -- v0.10.54: the "sent" sound plays with the end of the send animation (PRPGE_PDAContacts).
 Sent=function(a)
  if type(a.m)=='table' then removeId(M.sent,a.m.id);M.sent[#M.sent+1]=a.m end
  M.sentAt=now()
 end,
 Presence=function(a) if type(a.contacts)=='table' then M.contacts=list(a.contacts) end end,
 Nearby=function(a) M.nearby=list(a.list);M.nearbyAt=now() end,
 -- Someone near you wants to add you: an alert on screen (and in CONTACTS).
 Request=function(a)
  local u=tostring(a.u or '');if u=='' then return end
  for i,r in ipairs(M.requests) do if r.u==u then table.remove(M.requests,i);break end end
  M.requests[#M.requests+1]={u=u,n=tostring(a.n or u),look=a.look}
  local D=pda();if D and D.Sound then D.Sound('ContactRequest') end
  if PRPGE_ContactAlert and PRPGE_ContactAlert.Push then pcall(PRPGE_ContactAlert.Push,u) end
 end,
 ContactAdded=function(a)
  if type(a.contacts)=='table' then M.contacts=list(a.contacts) end
  local c=type(a.c)=='table' and a.c or {}
  M.dropRequest(c.u);M.addedAt=now();M.added=c
  local D=pda();if D and D.Sound then D.Sound('ContactAdded') end
  local p=player()
  if p and HaloTextHelper and HaloTextHelper.addText then pcall(HaloTextHelper.addText,p,T('ContactAddedNote','New contact')..': '..tostring(c.n or c.u or '')) end
 end,
 Declined=function(a)
  M.SetStatus(tostring(a.n or a.u or '')..' '..T('ContactDeclinedNote','declined your request.'),false)
  local D=pda();if D and D.Sound then D.Sound('ContactDeclined') end
 end,
 Deleted=function(a) removeId(a.box=='sent' and M.sent or M.inbox,tonumber(a.id)) end,
 Pinned=function(a) for _,m in ipairs(a.box=='sent' and M.sent or M.inbox) do if m.id==tonumber(a.id) then m.pin=a.on==true or nil end end end,
 ReadAll=function() for _,m in ipairs(M.inbox) do m.r=true end end,
 -- v0.10.88: a claimed gift: the transfer scene (to your inventory), like a purchase.
 Claimed=function(a)
  local ids={};if type(a.ids)=='table' then for i=1,#a.ids do ids[tonumber(a.ids[i]) or -1]=true end end
  local pay=false;for _,m in ipairs(M.inbox) do if ids[m.id] then m.claimed=true;m.r=true;if M.IsPay(m) then pay=true end end end   -- 1.0.12: a job's payment
  local lines,money=M.GiftLines(a.items);local first=lines[1]
  local name=first and first.text or '';if #lines>1 then name=name..'  +'..tostring(#lines-1) end
  local D=pda()
  if D and D.Trade and D.UI and D.UI.instance then
   pcall(D.Trade,D.UI.instance,{mode='gift',pay=pay,tr=a.tr,item=first and first.t or nil,qty=first and first.n or 1,name=name,from=a.fn and tostring(a.fn) or nil,money=money,voucher=first and first.voucher})
  end
  if D and D.Sound then D.Sound('TradeBuy') end
  M.claimedAt=now();M.lastClaim=lines
 end,
 Blocked=function(a) M.blocked={};if type(a.blocked)=='table' then for i=1,#a.blocked do M.blocked[#M.blocked+1]=tostring(a.blocked[i]) end end end,
 Result=function(a)
  local code=tostring(a.code or 'Failed')
  M.SetStatus(T('MailR'..code,code),a.ok==true);M.lastResult={ok=a.ok==true,op=a.op,code=code,at=now()}
  if not a.ok then local D=pda();if D and D.Sound then D.Sound('Deny') end end
  if code=='PinFull' then M.Sync(true) end   -- v0.10.88: the server's pins win
  if a.op=='StoryAnswer' and not a.ok then M.storyPending=nil end   -- v0.10.104
 end,
}
function M.OnServer(module,command,args)
 if module~=M.MODULE or type(args)~='table' then return end
 local h=M.HANDLERS[command];if h then local ok,err=pcall(h,args);if not ok then print('[PRPGE Mail] '..tostring(err)) end end
end
if Events and Events.OnServerCommand then Events.OnServerCommand.Add(M.OnServer) end
-- First sync a few seconds into the session (the unread dot works before the tab is opened).
if Events and Events.OnTick then
 local ticks=0
 local function first()
  ticks=ticks+1
  if ticks>=300 and player() then Events.OnTick.Remove(first);M.Sync(true) end
 end
 Events.OnTick.Add(first)
end
PRPGE_Mail=M
return M
