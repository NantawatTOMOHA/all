-- v0.10.53: SURVIVOR.NET mail (PDA "Contacts" tab). Server-authoritative: the
-- mailboxes live in the world ModData; clients only ask. Mail between survivors
-- of the same server, delivered at once to an online recipient (else waiting in
-- the inbox), with a block list and admin announcements to everyone.
-- v0.10.54: a private contact book. Contacts are added face to face: the server
-- lists the survivors standing near you, you send a request, it pops up on their
-- PDA and they accept or decline; an accepted contact is in both books. Mail
-- goes only to contacts (online or not). The server keeps a look snapshot of
-- every survivor (sex, skin, hair, beard, worn clothes) so their PDA portrait can
-- be drawn while they are offline.
-- A mail can also be sent by writing the exact character name of someone who is
-- not a contact: it arrives as an external, unverified mail and adds no contact.
local M={MODULE='PRPGEMail',STORE='PRPGE_Mail',SUBJECT=60,BODY=600,LINES=14,INBOX=100,SENT=50,GAP=5000,
 BOOK=100,REQUESTS=20,NEAR=12,REQ_GAP=3000,WORN=16}
local function single() return not ((isClient and isClient()) or (isServer and isServer()) or (isMultiplayer and isMultiplayer())) end
local function ms() return getTimestampMs and getTimestampMs() or 0 end
local function hours()
 local ok,h=pcall(function() return getGameTime():getWorldAgeHours() end)
 return ok and tonumber(h) or 0
end
local function user(p) return p and p.getUsername and tostring(p:getUsername() or '') or '' end
local function display(p)
 local ok,n=pcall(function() local d=p:getDescriptor();return d:getForename()..' '..d:getSurname() end)
 if ok and type(n)=='string' and n:gsub('%s','')~='' then return n end
 return user(p)
end
-- v0.10.72: world settings. Mail off: no mail at all (players, traders, survivors, the
-- network); traders off: their mails stay stored but are not shown.
local function cfg(key) local ok,v=pcall(function() return require('PRPGE_Settings').Get(key) end);return not ok or v~=false end
function M.Enabled() return cfg('MailEnabled') end
function M.Shown(m) return type(m)=='table' and (m.sys~='Trader' or cfg('TradersEnabled')) end
function M.Reply(p,command,args)
 if single() then if triggerEvent then triggerEvent('OnServerCommand',M.MODULE,command,args) end
 elseif p and sendServerCommand then sendServerCommand(p,M.MODULE,command,args) end
end
function M.Data()
 local d=ModData and ModData.getOrCreate and ModData.getOrCreate(M.STORE) or M._mem
 if not d then M._mem={};d=M._mem end
 d.users=d.users or {};d.next=tonumber(d.next) or 1
 return d
end
-- Cut to n bytes without splitting a UTF-8 letter; only printable text (body keeps line breaks).
function M.Clean(s,n,multi)
 s=tostring(s or ''):gsub('\r\n','\n'):gsub('\r','\n')
 if multi then s=s:gsub('[\1-\9\11-\31\127]','') else s=s:gsub('[\1-\31\127]',' ') end
 s=s:gsub('^%s+',''):gsub('%s+$','')
 if multi then
  local out,count={},0
  for ln in (s..'\n'):gmatch('([^\n]*)\n') do count=count+1;if count<=M.LINES then out[#out+1]=ln end end
  s=table.concat(out,'\n')
 end
 if #s>n then
  while n>0 do local b=s:byte(n+1);if b and b>=128 and b<192 then n=n-1 else break end end
  s=s:sub(1,n)
 end
 return s
end
function M.Box(d,u,name)
 local b=d.users[u]
 if not b then
  b={name=name or u,inbox={},sent={},blocked={},seen=hours()};d.users[u]=b
  -- First visit: a welcome mail from the network (translated on the client).
  b.inbox[1]={id=d.next,f='',fn='SURVIVOR.NET',to=u,tn=b.name,s='',b='',h=hours(),sys='Welcome'};d.next=d.next+1
 end
 if name and name~='' then b.name=name end
 b.inbox=b.inbox or {};b.sent=b.sent or {};b.blocked=b.blocked or {}
 b.book=b.book or {};b.reqIn=b.reqIn or {};b.reqOut=b.reqOut or {}
 return b
end
-- What the survivor looks like (for the portrait while they are offline).
function M.Look(p)
 local look={worn={}}
 pcall(function() look.f=p:isFemale()==true end)
 pcall(function()
  local hv=p:getHumanVisual()
  look.skin=tonumber(hv:getSkinTextureIndex())
  local hair=hv:getHairModel();if hair then look.hair=tostring(hair) end
  local beard=hv:getBeardModel();if beard then look.beard=tostring(beard) end
  local c=hv:getHairColor()
  if c and c.getRedFloat then look.hc={c:getRedFloat(),c:getGreenFloat(),c:getBlueFloat()} end
 end)
 pcall(function()
  local worn=p:getWornItems()
  for i=0,worn:size()-1 do
   if #look.worn>=M.WORN then break end
   local it=worn:get(i):getItem()
   if it and it.getFullType then look.worn[#look.worn+1]=tostring(it:getFullType()) end
  end
 end)
 return look
end
local function online()
 local set={}
 if single() then local p=getSpecificPlayer and getSpecificPlayer(0);if p then set[user(p)]=p end;return set end
 if getOnlinePlayers then
  local ok,list=pcall(getOnlinePlayers)
  if ok and list then for i=0,list:size()-1 do local o=list:get(i);local u=user(o);if u~='' then set[u]=o end end end
 end
 return set
end
local function count(t) local n=0;for _ in pairs(t or {}) do n=n+1 end;return n end
-- A visit refreshes the name and the look.
local function visit(d,p)
 local b=M.Box(d,user(p),display(p));b.seen=hours();b.look=M.Look(p);return b
end
local function entry(d,u,on)
 local b=d.users[u]
 return {u=u,n=b and b.name or u,on=on[u]~=nil,look=b and b.look or nil,seen=b and b.seen or nil}
end
function M.Contacts(d,me)
 local on=online();local out={};local mine=d.users[me]
 for u in pairs(mine and mine.book or {}) do out[#out+1]=entry(d,u,on) end
 -- Online first, then by name.
 table.sort(out,function(a,b) if a.on~=b.on then return a.on end;return tostring(a.n):lower()<tostring(b.n):lower() end)
 return out
end
local function requests(b)
 local out={}
 for u,r in pairs(b.reqIn or {}) do out[#out+1]={u=u,n=r.n or u,h=r.h} end
 table.sort(out,function(a,b2) return (a.h or 0)<(b2.h or 0) end)
 return out
end
-- v0.10.88: pinned mails and unclaimed gifts are never dropped.
-- v0.10.105: nor the mails of a survivor mission in progress (M.Locked, set by PRPGE_StoryServer).
local function kept(m) return m.pin or (type(m.gift)=='table' and not m.claimed) or (M.Locked~=nil and M.Locked(m)==true) end
local function trim(list,max)
 -- Over the limit: drop the oldest read mail first, then the oldest (v0.10.88: never a pinned one).
 while #list>max do
  local drop
  for i,m in ipairs(list) do if m.r and not kept(m) then drop=i;break end end
  if not drop then for i,m in ipairs(list) do if not kept(m) then drop=i;break end end end
  if not drop then break end
  table.remove(list,drop)
 end
end
local function copy(m) local c={};for k,v in pairs(m) do c[k]=v end;return c end
local function blocklist(b) local out={};for u in pairs(b.blocked) do out[#out+1]=u end;table.sort(out);return out end
function M.Sync(p)
 local d=M.Data();local me=user(p);if me=='' then return end
 local b=visit(d,p)
 local inbox=b.inbox
 if not cfg('TradersEnabled') then inbox={};for _,m in ipairs(b.inbox) do if M.Shown(m) then inbox[#inbox+1]=m end end end
 M.Reply(p,'Box',{inbox=inbox,sent=b.sent,contacts=M.Contacts(d,me),requests=requests(b),blocked=blocklist(b),now=hours(),me=me})
end
-- Light refresh of who is online (polled while the Contacts page is open).
function M.Presence(p)
 local d=M.Data();local me=user(p);if me=='' then return end
 visit(d,p)
 M.Reply(p,'Presence',{contacts=M.Contacts(d,me)})
end
local lastSend={}
-- Returns nil on success or an error code (UI_PRPGE_MailR<code>).
-- v0.10.54: the user name of the survivor whose character name is exactly this
-- (letter case and extra spaces ignored), or an error code.
local function norm(s) return tostring(s or ''):gsub('^%s+',''):gsub('%s+$',''):gsub('%s+',' '):lower() end
function M.ByName(d,name)
 local want=norm(name);if want=='' then return nil,'NoRecipient' end
 local found={}
 for u,b in pairs(d.users) do if norm(b.name)==want then found[u]=true end end
 for u,o in pairs(online()) do if norm(display(o))==want then found[u]=true end end
 local list={};for u in pairs(found) do list[#list+1]=u end
 if #list==0 then return nil,'NoSuchName' end
 if #list>1 then return nil,'Ambiguous' end
 return list[1]
end
function M.Send(p,args)
 local d=M.Data();local me=user(p);if me=='' then return 'Failed' end
 local to=type(args.to)=='string' and args.to or ''
 -- Written name instead of a contact: an external (unverified) mail, no contact is added.
 local ext=false
 if to=='' and type(args.name)=='string' and args.name~='' then
  local u,err=M.ByName(d,args.name);if not u then return err end
  to=u;ext=not (d.users[me] and d.users[me].book and d.users[me].book[u])
 end
 local subject=M.Clean(args.s,M.SUBJECT,false);local body=M.Clean(args.b,M.BODY,true)
 if to=='' then return 'NoRecipient' end
 if to==me then return 'Self' end
 -- v0.10.88: a gift (up to 5 items of the sender's inventory), only to a contact.
 -- v0.10.89: no gifts between survivors for now (traders only): a mail carrying one is refused, nothing is taken.
 local gift=nil
 if type(args.gift)=='table' and #args.gift>0 then return 'GiftOff' end
 if body=='' and subject=='' and not gift then return 'Empty' end
 local t=ms();if lastSend[me] and t-lastSend[me]<M.GAP then return 'TooFast' end
 local on=online()
 if not d.users[to] and not on[to] then return 'Unknown' end
 local mine=M.Box(d,me,display(p));local theirs=M.Box(d,to,on[to] and display(on[to]) or nil)
 if not mine.book[to] and not ext then return 'NotContact' end
 if theirs.blocked[me] then return 'Blocked' end
 if gift and not M.TakeGift(p,gift) then return M.Kept() and 'ItemsKept' or 'GiftMissing' end
 lastSend[me]=t
 local m={id=d.next,f=me,fn=mine.name,to=to,tn=theirs.name,s=subject,b=body,h=hours(),ext=ext or nil,gift=gift};d.next=d.next+1
 theirs.inbox[#theirs.inbox+1]=m;trim(theirs.inbox,M.INBOX)
 local s=copy(m);s.r=true;mine.sent[#mine.sent+1]=s;trim(mine.sent,M.SENT)
 M.Reply(p,'Sent',{m=s})
 -- Online: at once. Offline: it waits in the inbox for their next visit.
 if on[to] then M.Reply(on[to],'New',{m=m}) end
 return nil
end
local function find(list,id) for i,m in ipairs(list) do if m.id==id then return i,m end end end
function M.Read(p,args)
 local b=M.Data().users[user(p)];if not b then return end
 local _,m=find(b.inbox,tonumber(args.id));if m then m.r=true end
end
function M.Delete(p,args)
 local b=M.Data().users[user(p)];if not b then return end
 local list=args.box=='sent' and b.sent or b.inbox;local i=find(list,tonumber(args.id))
 if i and M.Locked and M.Locked(list[i]) then M.Reply(p,'Result',{ok=false,code='StoryLocked',op='Delete'});return end   -- v0.10.105
 if i then table.remove(list,i) end
 M.Reply(p,'Deleted',{id=tonumber(args.id),box=args.box=='sent' and 'sent' or 'inbox'})
end
-- v0.10.88: a whole folder at once (what the survivor sees; pinned mails stay), pins, all read.
M.PINS=20
function M.DeleteAll(p,args)
 local b=M.Data().users[user(p)];if not b then return end
 local box=args.box=='sent' and 'sent' or 'inbox';local keep={}
 for _,m in ipairs(b[box]) do if kept(m) or not M.Shown(m) then keep[#keep+1]=m end end
 b[box]=keep;M.Sync(p)
end
function M.Pin(p,args)
 local b=M.Data().users[user(p)];if not b then return end
 local box=args.box=='sent' and 'sent' or 'inbox';local _,m=find(b[box],tonumber(args.id));if not m then return end
 if args.on==false then m.pin=nil
 elseif not m.pin then
  local n=0;for _,x in ipairs(b[box]) do if x.pin then n=n+1 end end
  if n>=M.PINS then M.Reply(p,'Result',{ok=false,code='PinFull',op='Pin'});return end
  m.pin=true
 end
 M.Reply(p,'Pinned',{id=m.id,box=box,on=m.pin==true})
end
-- v0.10.88: gifts. Items given by the server; each gift is claimed once (the mail is marked first).
M.GIFT_MAX=5
function M.ParseGift(v)
 if type(v)~='table' then return nil end
 local by,order,total={},{},0
 for i=1,#v do
  local g=v[i];local t,n='',0
  if type(g)=='table' then t=tostring(g.t or '');n=math.floor(tonumber(g.n) or 0) end
  if t=='' or n<1 or not t:find('.',1,true) then return nil,'GiftBad' end
  if not by[t] then by[t]=0;order[#order+1]=t end;by[t]=by[t]+n;total=total+n
 end
 if total==0 then return nil end
 if total>M.GIFT_MAX then return nil,'GiftTooMany' end
 local out={};for _,t in ipairs(order) do out[#out+1]={t=t,n=by[t]} end;return out
end
function M.TakeGift(p,gift)
 local ok,TS=pcall(require,'PRPGE_TradersServer');if not ok or type(TS)~='table' then return false end
 -- v0.10.110: a need of the currency is an amount in dollars (bills and $100 bundles, change given)
 local TD=PRPGE_TradersData;local cur=TD and TD.CURRENCY or 'Base.Money'
 -- Survivor PDA 1.0.4f: an entry with a tag ("any book") or other item types (any Gold Ring) takes any of them
 local function any(g) return (g.tag or g.alt) and TS.CountAny end
 for _,g in ipairs(gift) do if g.t==cur then if TS.Money(p)<g.n then return false end elseif any(g) then if TS.CountAny(p,g)<g.n then return false end elseif TS.Count(p,g.t)<g.n then return false end end
 for _,g in ipairs(gift) do if g.t==cur then if not TS.Charge(p,g.n) then return false end elseif any(g) then if not TS.TakeAny(p,g,g.n) then return false end elseif not TS.Take(p,g.t,g.n) then return false end end
 return true
end
-- 1.0.8: the last hand-in failed only because the survivor's kept items (equipped, attached, favourite, not empty, on a keyring) stayed
function M.Kept() local f=PRPGE_TradersKept;if type(f)~='function' then return false end;local ok,v=pcall(f);return ok and v==true end
local function giveGift(p,m)
 local inv=p:getInventory();local given={}
 for _,g in ipairs(m.gift) do
  if g.v then
   local ok,TS=pcall(require,'PRPGE_TradersServer')
   if ok and type(TS)=='table' and TS.Voucher then TS.Voucher(user(p),g) end
   given[#given+1]={v=1,tr=g.tr,pct=g.pct,h=g.h}
  elseif (g.t=='Base.Money' or g.t=='Base.MoneyBundle') and not require('PRPGE_Currency').IsDefault(require('PRPGE_Currency').Spec(nil)) then
   -- 1.0.9: dollars in the world's currency
   local Cur=require 'PRPGE_Currency';local sp=Cur.Spec(nil);local usd=math.max(0,math.floor(tonumber(g.n) or 0))*(g.t=='Base.MoneyBundle' and 100 or 1)
   local paid=Cur.Pay(p,usd,sp);given[#given+1]={t=sp.item,n=math.floor(paid/sp.value+.5)}
  else
   local n=0
   for _=1,math.max(0,math.floor(tonumber(g.n) or 0)) do
    local ok,it=pcall(function() return inv:AddItem(g.t) end)
    if ok and it and g.box then pcall(function() require('RPG_Shared_BoxCatalog').markItem(it,g.box) end) end   -- 1.0.9: a custom Mystery Box
    if ok and it then n=n+1;if sendAddItemToContainer then pcall(sendAddItemToContainer,inv,it) end end
   end
   given[#given+1]={t=g.t,n=n}
  end
 end
 return given
end
function M.Claim(p,args)
 local b=M.Data().users[user(p)];if not b then return 'Failed' end
 local ids=type(args.ids)=='table' and args.ids or {args.id}
 local items,done,from,tr={},{},nil,nil
 for i=1,#ids do
  local _,m=find(b.inbox,tonumber(ids[i]))
  if m and type(m.gift)=='table' and not m.claimed then
   m.claimed=true;m.r=true   -- marked first: a second request never gives it again
   for _,g in ipairs(giveGift(p,m)) do items[#items+1]=g end
   done[#done+1]=m.id;from=from or m.fn;tr=tr or m.tr
  end
 end
 if #done==0 then local _,m=find(b.inbox,tonumber(ids[1]));return (m and m.gift and m.claimed) and 'GiftClaimed' or 'NoGift' end
 M.Reply(p,'Claimed',{ids=done,items=items,fn=from,tr=tr})
 return nil
end
function M.ReadAll(p)
 local b=M.Data().users[user(p)];if not b then return end
 for _,m in ipairs(b.inbox) do m.r=true end;M.Reply(p,'ReadAll',{})
end
function M.Block(p,args)
 local d=M.Data();local me=user(p);local who=type(args.u)=='string' and args.u or ''
 if who=='' or who==me then return end
 local b=M.Box(d,me,display(p))
 if args.on==false then b.blocked[who]=nil else b.blocked[who]=true;b.reqIn[who]=nil end
 M.Reply(p,'Blocked',{blocked=blocklist(b)})
end
----------------------------------------------------------------------------
-- Contact book (v0.10.54).
----------------------------------------------------------------------------
local function square(o)
 local ok,x,y,z=pcall(function() return o:getX(),o:getY(),o:getZ() end)
 if ok then return tonumber(x),tonumber(y),tonumber(z) or 0 end
end
-- Within M.NEAR tiles on the same floor (one floor of tolerance for stairs).
local function alive(o) local ok,dead=pcall(function() return o:isDead() end);return not (ok and dead) end
function M.Near(a,b)
 if not alive(a) or not alive(b) then return false end   -- v0.10.86: never a dead survivor
 local ax,ay,az=square(a);local bx,by,bz=square(b)
 if not ax or not bx then return false end
 local dx,dy=ax-bx,ay-by
 return dx*dx+dy*dy<=M.NEAR*M.NEAR and math.abs((az or 0)-(bz or 0))<=1,math.sqrt(dx*dx+dy*dy)
end
-- The survivors around you that are not in your book yet.
function M.Nearby(p)
 local d=M.Data();local me=user(p);if me=='' then return end
 local b=visit(d,p);local out={}
 for u,o in pairs(online()) do
  if u~=me and not b.book[u] then
   local near,dist=M.Near(p,o)
   if near then out[#out+1]={u=u,n=display(o),dist=math.floor((dist or 0)*10+.5)/10,sent=b.reqOut[u]==true,look=M.Look(o)} end
  end
 end
 table.sort(out,function(a,c) return a.dist<c.dist end)
 M.Reply(p,'Nearby',{list=out})
end
local lastReq={}
function M.Request(p,args)
 local d=M.Data();local me=user(p);if me=='' then return 'Failed' end
 local to=type(args.u)=='string' and args.u or ''
 if to=='' then return 'NoRecipient' end
 if to==me then return 'Self' end
 local t=ms();if lastReq[me] and t-lastReq[me]<M.REQ_GAP then return 'TooFast' end
 local on=online();local o=on[to]
 if not o then return 'NotNear' end
 if not M.Near(p,o) then return 'NotNear' end
 local mine=visit(d,p);local theirs=M.Box(d,to,display(o))
 if mine.book[to] then return 'Already' end
 if theirs.blocked[me] then return 'Blocked' end
 if count(mine.book)>=M.BOOK or count(theirs.book)>=M.BOOK then return 'BookFull' end
 lastReq[me]=t
 -- They asked you first: accepting yours is accepting theirs.
 if mine.reqIn[to] then return M.Answer(p,{u=to,accept=true}) end
 if count(theirs.reqIn)>=M.REQUESTS and not theirs.reqIn[me] then return 'BookFull' end
 theirs.reqIn[me]={n=mine.name,h=hours()};mine.reqOut[to]=true
 M.Reply(o,'Request',{u=me,n=mine.name,look=mine.look})
 return 'RequestSent'
end
local function added(d,a,b,on)
 if on[a] then M.Reply(on[a],'ContactAdded',{c=entry(d,b,on),contacts=M.Contacts(d,a)}) end
end
function M.Answer(p,args)
 local d=M.Data();local me=user(p);if me=='' then return 'Failed' end
 local from=type(args.u)=='string' and args.u or ''
 local mine=visit(d,p);local r=mine.reqIn[from]
 if not r then return 'NoRequest' end
 mine.reqIn[from]=nil
 local theirs=M.Box(d,from,nil);theirs.reqOut[me]=nil
 local on=online()
 if args.accept==true then
  if count(mine.book)>=M.BOOK or count(theirs.book)>=M.BOOK then return 'BookFull' end
  mine.book[from]=true;theirs.book[me]=true;mine.reqOut[from]=nil;theirs.reqIn[me]=nil
  added(d,me,from,on);added(d,from,me,on)
  return 'Accepted'
 end
 if on[from] then M.Reply(on[from],'Declined',{u=me,n=mine.name}) end
 return 'Declined'
end
-- Removing a contact takes you out of their book too (the book is mutual).
function M.Remove(p,args)
 local d=M.Data();local me=user(p);local who=type(args.u)=='string' and args.u or ''
 local mine=M.Box(d,me,display(p));if not mine.book[who] then return 'NotContact' end
 mine.book[who]=nil;local theirs=d.users[who];if theirs and theirs.book then theirs.book[me]=nil end
 local on=online()
 M.Reply(p,'Presence',{contacts=M.Contacts(d,me)})
 if on[who] then M.Reply(on[who],'Presence',{contacts=M.Contacts(d,who)}) end
 return 'Removed'
end
-- v0.10.57: a mail from the network or a trader (texts are keys, translated on the
-- client): fields sys (e.g. 'Trader'), fn (sender name), tr, ev, item, money...
function M.SystemMail(u,fields)
 if type(u)~='string' or u=='' or not M.Enabled() then return nil end
 local d=M.Data();local on=online()
 local b=M.Box(d,u,on[u] and display(on[u]) or nil)
 local m={id=d.next,f='',fn=tostring(fields.fn or 'SURVIVOR.NET'),to=u,tn=b.name,s='',b='',h=hours()};d.next=d.next+1
 for k,v in pairs(fields) do if k~='id' and k~='to' then m[k]=v end end
 b.inbox[#b.inbox+1]=m;trim(b.inbox,M.INBOX)
 if on[u] then M.Reply(on[u],'New',{m=m}) end
 return m
end
local function canAnnounce(p)
 if single() then return true end
 local ok,SS=pcall(require,'PRPGE_SettingsServer')
 if ok and type(SS)=='table' and SS.CanEdit then local ok2,v=pcall(SS.CanEdit,p);if ok2 then return v==true end end
 local lvl=p and p.getAccessLevel and tostring(p:getAccessLevel() or ''):lower() or ''
 return lvl=='admin'
end
-- Admin announcement: one network mail to every known survivor.
function M.Announce(p,args)
 if not canAnnounce(p) then return 'Denied' end
 local subject=M.Clean(args.s,M.SUBJECT,false);local body=M.Clean(args.b,M.BODY,true)
 if body=='' and subject=='' then return 'Empty' end
 local d=M.Data();local on=online();local h=hours()
 for u,o in pairs(on) do M.Box(d,u,display(o)) end
 for u,b in pairs(d.users) do
  local m={id=d.next,f='',fn='SURVIVOR.NET',to=u,tn=b.name,s=subject,b=body,h=h,sys='Announce'};d.next=d.next+1
  b.inbox[#b.inbox+1]=m;trim(b.inbox,M.INBOX)
  if on[u] then M.Reply(on[u],'New',{m=m}) end
 end
 return nil
end
-- v0.10.104: commands other modules add (PRPGE_StoryServer: StorySync, StoryAnswer).
M.EXTRA=M.EXTRA or {}
local function result(p,op,code,okCodes) M.Reply(p,'Result',{ok=okCodes[code]==true,code=code,op=op}) end
local HANDLERS={
 Sync=function(p) M.Sync(p) end,
 Presence=function(p) M.Presence(p) end,
 Send=function(p,a) local e=M.Send(p,a);M.Reply(p,'Result',{ok=e==nil,code=e or 'Sent',op='Send'}) end,
 Read=function(p,a) M.Read(p,a) end,
 Delete=function(p,a) M.Delete(p,a) end,
 DeleteAll=function(p,a) M.DeleteAll(p,a) end,
 Pin=function(p,a) M.Pin(p,a) end,
 ReadAll=function(p) M.ReadAll(p) end,
 Claim=function(p,a) local e=M.Claim(p,a);if e then M.Reply(p,'Result',{ok=false,code=e,op='Claim'}) end end,
 Block=function(p,a) M.Block(p,a) end,
 Nearby=function(p) M.Nearby(p) end,
 Request=function(p,a) result(p,'Request',M.Request(p,a),{RequestSent=true,Accepted=true}) end,
 Answer=function(p,a) result(p,'Answer',M.Answer(p,a),{Accepted=true,Declined=true}) end,
 Remove=function(p,a) result(p,'Remove',M.Remove(p,a),{Removed=true}) end,
 Announce=function(p,a) local e=M.Announce(p,a);M.Reply(p,'Result',{ok=e==nil,code=e or 'Announced',op='Announce'}) end,
}
function M.Handle(p,command,args)
 local h=HANDLERS[command] or M.EXTRA[command];if not h or not p then return false end
 if not M.Enabled() then
  if command=='Sync' then M.Reply(p,'Box',{inbox={},sent={},contacts={},requests={},blocked={},now=hours(),me=user(p),disabled=true})
  elseif command~='Presence' and command~='Read' then M.Reply(p,'Result',{ok=false,code='FeatureDisabled',op=command}) end
  return false
 end
 local ok,err=pcall(h,p,type(args)=='table' and args or {})
 if not ok then print('[PRPGE Mail] '..tostring(command)..': '..tostring(err)) end
 return ok
end
if Events and Events.OnClientCommand then
 Events.OnClientCommand.Add(function(module,command,p,args) if module==M.MODULE then M.Handle(p,command,args) end end)
end
-- Single player: the client calls the server side directly (the network mail only).
PRPGE_SP_Mail=function(p,command,args) if not single() then return false end;return M.Handle(p,command,args) end
return M
