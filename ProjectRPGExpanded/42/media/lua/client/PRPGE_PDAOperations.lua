local Words=require 'PRPGE_Words'   -- 1.0.1: Chinese line breaks
-- v0.10.57: PDA "Operations" tab: the jobs taken from SURVIVOR.NET traders. Up to
-- three followed at a time (slots), each with who it is for, the objective, the
-- progress and the reward: HAND IN when done, ABANDON (asks first; the trader takes
-- it badly). Below: jobs offered and not answered yet, to ACCEPT or DECLINE.
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local TD=require 'PRPGE_TradersData'
local TC=require 'PRPGE_TradersClient'
local TV=require 'PRPGE_PDATraders'
local O={state={confirm=nil}}
local P=PDA.P
local amber={1,.70,.26};local red={1,.36,.30};local gold={1,.83,.40}
local T=TC.T
local function now() return (getTimestampMs and getTimestampMs() or 0)/1000 end
-- 1.0.8: the server is asked once when the page opens, then every 15 s while it stays open (it was every 3-4 s)
local pageSeen,pageAsked,invDirty={},{},false
if Events and Events.OnRefreshInventoryWindowContainers then Events.OnRefreshInventoryWindowContainers.Add(function(_,reason) if reason=='end' then invDirty=true end end) end
if Events and Events.OnContainerUpdate then Events.OnContainerUpdate.Add(function() invDirty=true end) end
local carried,carriedAt=nil,-100
local function pageSync(key,ask)
 local t=now();local last=pageSeen[key];pageSeen[key]=t;local since=t-(pageAsked[key] or -100)
 if t-carriedAt>=1 then   -- the carried weight changes with every item picked up or dropped (bags included)
  carriedAt=t;local ok,w=pcall(function() return getSpecificPlayer(0):getInventory():getCapacityWeight() end)
  if ok and w then if carried and math.abs(w-carried)>.001 then invDirty=true end;carried=w end
 end
 if not last or t-last>.5 or since>=15 or (invDirty and since>=3) then invDirty=false;pageAsked[key]=t;ask() end   -- the inventory changed: within 3 s
end
local function tm() return getTextManager() end
local function ts() return PDA.TextScale and PDA.TextScale() or 1 end
local function width(s,font) return tm():MeasureStringX(font or UIFont.Small,tostring(s))*ts() end
local function lh(font) return tm():MeasureStringY(font or UIFont.Small,'Ag')*ts() end
-- v0.10.78: text shrinks at most to 85 %; longer text is cut with "..." (never tiny, never unreadable).
local cuts,ncuts={},0
local function chop(s) local i=#s;while i>1 and s:byte(i)>=128 and s:byte(i)<192 do i=i-1 end;return s:sub(1,i-1) end
local function line(ui,s,x,y,maxW,c,font,a)
 s=tostring(s);local w=width(s,font);local sc=w>maxW and maxW/math.max(1,w) or 1
 if sc<.85 and maxW>0 then
  local k=s..'|'..math.floor(maxW)..'|'..tostring(font)..'|'..ts();local cut=cuts[k]
  if not cut then
   cut=s;while #cut>1 and width(cut..'...',font)*.85>maxW do cut=chop(cut) end
   cut=cut..'...';if ncuts>600 then cuts,ncuts={},0 end;cuts[k]=cut;ncuts=ncuts+1
  end
  s=cut;w=width(s,font);sc=math.min(1,maxW/math.max(1,w))
 end
 ui:drawTextZoomed(s,x,y,sc*ts(),c[1],c[2],c[3],a or 1,font or UIFont.Small);return sc
end
local function inside(x,y,r) return r and x>=r.x and y>=r.y and x<r.x+r.w and y<r.y+r.h end
local icons={}
local function glyph(ui,name,x,y,s,c,a)
 if icons[name]==nil then icons[name]=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_Info'..name..'.png') or false end
 if icons[name] then ui:drawTextureScaled(icons[name],x,y,s,s,a or 1,c[1],c[2],c[3]) end
end
local nodeIcons={}
local function traderIcon(ui,id,x,y,s,a)
 if nodeIcons[id]==nil then nodeIcons[id]=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_Trader_'..tostring(id)..'.png') or false end
 if nodeIcons[id] then ui:drawTextureScaled(nodeIcons[id],x,y,s,s,a or 1,1,1,1) end
end
local function key(ui,r,label,active,hover,c,disabled)
 c=disabled and P.muted or c or P.accent
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,6,active and P.buttonHover or hover and not disabled and P.button or P.screen,1)
 ui:drawRectBorder(r.x,r.y,r.w,r.h,disabled and .2 or active and .95 or hover and .7 or .35,c[1],c[2],c[3])
 local w=math.min(width(label),r.w-8)
 line(ui,label,r.x+(r.w-w)/2,r.y+(r.h-lh())/2,r.w-8,disabled and P.muted or active and P.text or c,nil,disabled and .5 or 1)
end
local function hit(ui,r,fn,id) ui._opHits[#ui._opHits+1]={r=r,fn=fn,id=id} end
-- 1.0.8: more copies carried than needed: the survivor picks which ones in a popup (PRPGE_PDAPicker)
local Pick=require 'PRPGE_PDAPicker'
local function giveChosen(page,asked,need,send)
 local p=getSpecificPlayer and getSpecificPlayer(0);local rows=Pick.Scan(p,asked)
 if #rows>need then Pick.Open{page=page,asked=asked,need=need,onPick=send} else send(nil) end
end
local function kindIcon(m) return TV.KindIcon(m) end
local function card(ui,r,m,mx,my,offer)
 local done=not offer and (m.progress or 0)>=(m.n or 1)
 local c=done and P.phosphor or offer and amber or P.accent
 PDA.Panel(ui,r.x,r.y,r.w,r.h,c)
 local s=math.min(56,r.h-20);traderIcon(ui,m.tr,r.x+12,r.y+12,s)
 local tx=r.x+s+24;local kw=math.min(150,r.w*.22);local tw=r.x+r.w-kw-22-tx
 -- v0.10.61: the wanted item, large, in a well next to the job's info.
 local tex=(m.kind=='deliver' or m.kind=='craft' or m.kind=='recover') and m.item and TC.ItemIcon(m.item) or nil
 if tex then
  local is=math.min(52,r.h-24);local ix=r.x+r.w-kw-22-is-6;local iy=r.y+(r.h-is)/2
  TC.DrawIcon(ui,tex,ix,iy,is)   -- v0.10.78: no dark box behind the item icon; v0.10.79: crisp
  tw=tw-is-18
 end
 line(ui,TC.MissionTitle(m),tx,r.y+10,tw,c,UIFont.Medium)
 local y=r.y+14+lh(UIFont.Medium)
 -- v0.10.60: a mailed offer says when it ends.
 local who=T('OpFor','For')..': '..TC.TraderName(m.tr)
 if offer and m.expiresIn then who=who..'   /   '..T('OpOfferExpires','Offer ends in')..' '..TC.Duration(TC.Left(m.expiresIn)) end
 local PC=PRPGE_TraderPlacesClient;if PC and type(m.place)=='table' then who=who..'   /   '..PC.Where(m) end   -- 1.0.11: where and how far
 line(ui,who,tx,y,tw,P.muted);y=y+lh()+4
 if tex then TC.DrawIcon(ui,tex,tx,y-1,lh()+4) else glyph(ui,kindIcon(m),tx,y,lh()+2,P.text) end
 line(ui,TC.MissionGoal(m),tx+lh()+8,y,tw-lh()-8,P.text);y=y+lh()+6
 if not offer then
  -- Progress: the count at the right of the objective, the bar under it.
  local pt=tostring(m.progress or 0)..' / '..tostring(m.n or 0);line(ui,pt,tx+tw-width(pt),y-lh()-6,tw*.3,done and P.phosphor or P.muted)
  local frac=(m.progress or 0)/math.max(1,m.n or 1)
  ui:drawRect(tx,y,tw,8,1,P.well[1],P.well[2],P.well[3]);ui:drawRect(tx,y,tw*math.min(1,frac),8,1,c[1],c[2],c[3])
  y=y+14
 end
 line(ui,T('TrReward','Reward')..': '..TV.RewardText(m.reward),tx,y,tw,gold,nil,.9)
 -- Keys.
 local kh=lh()+12;local k1={x=r.x+r.w-kw-12,y=r.y+12,w=kw,h=kh};local k2={x=k1.x,y=k1.y+kh+8,w=kw,h=kh}
 if offer then
  local full=#(TC.state and TC.state.active or {})>=TD.MAX_ACTIVE
  key(ui,k1,T('ContactAccept','ACCEPT'),false,inside(mx,my,k1),P.accent,full)
  if not full then hit(ui,k1,function() TC.Ask('Accept',{mid=m.mid}) end,'accept:'..m.mid) end
  key(ui,k2,T('ContactDecline','DECLINE'),false,inside(mx,my,k2),red)
  hit(ui,k2,function() O.state.confirm={op='Decline',mid=m.mid,q=T('OpDeclineConfirm','Decline this job? [NAME] will not like it.'):gsub('%[NAME%]',TC.TraderName(m.tr))} end,'decline:'..m.mid)
 else
  local deliver=m.kind=='deliver' or m.kind=='craft' or m.kind=='recover'
  local PC=PRPGE_TraderPlacesClient
  if not done and PC and type(m.place)=='table' then   -- 1.0.11: a placed job not done yet: follow it on the HUD and the map
   local on=PC.TrackedId()==m.mid;key(ui,k1,on and T('ALJP_tracking','TRACKING') or T('ALJP_track','TRACK'),on,inside(mx,my,k1),on and P.phosphor or P.accent)
   local mid=m.mid;hit(ui,k1,function() PC.Track(mid) end,'track:'..m.mid)
  else key(ui,k1,deliver and T('OpHandIn','HAND IN') or T('OpCollect','COLLECT'),done,inside(mx,my,k1),P.phosphor,not done) end
  if done then hit(ui,k1,function() if deliver and m.item then giveChosen('ops',m.item,tonumber(m.n) or 1,function(ids) TC.Ask('TurnIn',{mid=m.mid,ids=ids}) end) else TC.Ask('TurnIn',{mid=m.mid}) end end,'turnin:'..m.mid) end
  key(ui,k2,T('OpAbandon','ABANDON'),false,inside(mx,my,k2),red)
  hit(ui,k2,function() O.state.confirm={op='Abandon',mid=m.mid,q=T('OpAbandonConfirm','Abandon this job? [NAME] will lose trust in you.'):gsub('%[NAME%]',TC.TraderName(m.tr))} end,'abandon:'..m.mid)
 end
end
-- v0.10.104 (WIP): survivor missions (mails answered with one of three replies; PRPGE_StoryServer).
local function wrap(s,maxW)
 local out={}
 for para in (tostring(s)..'\n'):gmatch('([^\n]*)\n') do
  local cur=''
  local ws,js=Words.Split(para)
  for i,word in ipairs(ws) do local cand=cur=='' and word or cur..js[i];if cur~='' and width(cand)>maxW then out[#out+1]=cur;cur=word else cur=cand end end
  out[#out+1]=cur
 end
 return out
end
function O.OpenMission(x)
 local C=PRPGE_PDAContacts;if not C or not C.OpenMission then return false end
 if C.OpenMission(x) then PDA.Tab='contacts';return true end
 return false
end
-- v0.10.106 (WIP): survivor missions are tracked here (not in mail). Left: ACTIVE / COMPLETED / FAILED and the list;
-- right: the chosen mission (status, outcome, the conversation, in full once it is over, OPEN MAIL). When a survivor
-- asks for an item: a DELIVER card with the item, DELIVER / REFUSE - the same two answers as in the mail.
local sky={.45,.80,1}
function O.Confirm(ui,r,mx,my)
 local cf=O.state.confirm;if not cf then return false end
 ui._opHits={};ui._mailHits={}
 ui:drawRect(r.x+2,r.y+2,r.w-4,r.h-4,.82,P.screen[1],P.screen[2],P.screen[3])
 local bw=math.min(r.w-60,480);local ls=wrap(cf.q,bw-76);local bh=#ls*(lh()+4)+math.max(28,lh()+12)+56
 local box={x=r.x+(r.w-bw)/2,y=r.y+(r.h-bh)/2,w=bw,h=bh};local c=cf.c or red
 PDA.Panel(ui,box.x,box.y,box.w,box.h,c)
 if cf.item then local TCl=PRPGE_TradersClient;local tex=TCl and TCl.ItemIcon and TCl.ItemIcon(cf.item);if tex then TCl.DrawIcon(ui,tex,box.x+14,box.y+14,32) end
 else glyph(ui,'Danger',box.x+16,box.y+16,28,c) end
 local y=box.y+20;for _,ln in ipairs(ls) do line(ui,ln,box.x+56,y,box.w-72,P.text);y=y+lh()+4 end
 local kh=math.max(28,lh()+12);local kw=math.floor((box.w-40)/2);local ky=box.y+box.h-kh-16
 local yr={x=box.x+16,y=ky,w=kw,h=kh};local nr={x=box.x+24+kw,y=ky,w=kw,h=kh}
 key(ui,yr,cf.yes,false,inside(mx,my,yr),c);hit(ui,yr,function() O.state.confirm=nil;cf.fn() end,'confirm_yes')
 key(ui,nr,T('MailCancel','CANCEL'),false,inside(mx,my,nr),P.muted);hit(ui,nr,function() O.state.confirm=nil end,'confirm_no')
 return true
end
function O.Deliver(x,c)
 local Mail=PRPGE_Mail;local m=Mail and Mail.MailFor(x);local need=Mail and Mail.DeliveryNeed(x)
 if not m or not need then return false end
 local item=Mail.ItemText(need);local who=Mail.StoryFrom(x.st)
 if c==1 then
  O.state.confirm={q=(T('MisSendQ','Send [ITEM] to [NAME]?'):gsub('%[ITEM%]',item):gsub('%[NAME%]',who)),yes=T('MisDeliver','DELIVER'),c=P.phosphor,item=need[1].t,
   fn=function() Mail.StoryAnswer(m,1,Mail.TradeInfo(need,who)) end}
 else
  O.state.confirm={q=(T('MisRefuseQ','Refuse [NAME]? You will not send [ITEM].'):gsub('%[ITEM%]',item):gsub('%[NAME%]',who)),yes=T('MisRefuse','REFUSE'),c=red,
   fn=function() Mail.StoryAnswer(m,2) end}
 end
 return true
end
-- The delivery card on top of the mission (returns its height).
function O.DeliveryCard(ui,pane,x,mx,my)
 local Mail=PRPGE_Mail;local need,def=Mail.DeliveryNeed(x);if not need then return 0 end
 local TCl=PRPGE_TradersClient;local kh=lh()+12;local ch=math.max(lh(UIFont.Medium)+lh()*3+44,kh*2+30)
 local cr={x=pane.x+10,y=pane.y+10,w=pane.w-20,h=ch}
 local crit=Mail.StoryCritical(x.st,x.step);local c=crit and red or sky;local pulse=PDA.Animated() and (.65+.35*math.sin(now()*5)) or 1
 if PDA.Animated() then for k=3,1,-1 do ui:drawRectBorder(cr.x-k,cr.y-k,cr.w+2*k,cr.h+2*k,(.10+.15*pulse)*(4-k)/3,c[1],c[2],c[3]) end end
 PDA.Panel(ui,cr.x,cr.y,cr.w,cr.h,c)
 local is=math.min(64,ch-24);local tex=TCl and TCl.ItemIcon and TCl.ItemIcon(need[1].t)
 if tex then TCl.DrawIcon(ui,tex,cr.x+14,cr.y+(ch-is)/2,is) else glyph(ui,'Parcel',cr.x+14,cr.y+(ch-is)/2,is,c) end
 local kw=math.min(170,cr.w*.24);local tx=cr.x+is+28;local tw=cr.x+cr.w-kw-24-tx
 line(ui,(T('MisDeliverTitle','Deliver: [ITEM]'):gsub('%[ITEM%]',Mail.ItemText(need))),tx,cr.y+10,tw,c,UIFont.Medium)
 local left=Mail.MinutesLeft(x) or 0
 local who=T('OpFor','For')..': '..Mail.StoryFrom(x.st)..'   /   '..(T('MisAnswerIn','Answer within [T]'):gsub('%[T%]',Mail.LeftText(left)))
 line(ui,who,tx,cr.y+14+lh(UIFont.Medium),tw,P.muted)
 line(ui,Mail.StoryText(x.st,x.step,'O1'),tx,cr.y+18+lh(UIFont.Medium)+lh(),tw,P.text)
 local have=Mail.HaveItems(need)
 if not have then line(ui,T('MisNoItem',"You don't carry it"),tx,cr.y+22+lh(UIFont.Medium)+lh()*2,tw,amber,nil,.9) end
 local k1={x=cr.x+cr.w-kw-12,y=cr.y+(ch-kh*2-8)/2,w=kw,h=kh};local k2={x=k1.x,y=k1.y+kh+8,w=kw,h=kh}
 local pend=Mail.storyPending and Mail.storyPending.mid==x.mid and now()-Mail.storyPending.at<6
 key(ui,k1,T('MisDeliver','DELIVER'),have and not pend,inside(mx,my,k1),P.phosphor,not have or pend)
 if have and not pend then hit(ui,k1,function() O.Deliver(x,1) end,'deliver:'..tostring(x.mid)) end
 key(ui,k2,T('MisRefuse','REFUSE'),false,inside(mx,my,k2),red,pend)
 if not pend then hit(ui,k2,function() O.Deliver(x,2) end,'refuse:'..tostring(x.mid)) end
 return ch+14
end
-- Survivor PDA 1.0.5: FACTION AFFAIRS, the missions of Project A-Life factions (shown while that mod is active, or
-- while its missions are on record); the same list and answers as the survivor missions
local okC,Compat=pcall(require,'PRPGE_Compat')
function O.FactionsOn()
 if okC and type(Compat)=='table' and Compat.Active and Compat.Active('ProjectALifeNPCs') then return true end
 local Mail=PRPGE_Mail;if not (Mail and Mail.IsFaction and Mail.story) then return false end
 for _,x in ipairs(Mail.story) do if Mail.IsFaction(x) then return true end end
 return false
end
function O.Missions(ui,r,mx,my,fac)   -- 1.0.5: fac = the faction affairs
 local Mail=PRPGE_Mail;local C=PRPGE_PDAContacts;if not Mail or not C then return end
 local k=fac==true
 pageSync(k and 'factions' or 'missions',function() Mail.Sync(true) end);ui._mailHits={};ui._lists={}
 local y=r.y+8
 line(ui,k and T('OpTabFactions','FACTION AFFAIRS') or T('OpTabMissions','SURVIVOR MISSIONS'),r.x+16,y,r.w*.55,P.accent,UIFont.Medium)
 local nd,nf=#Mail.Missions('done',k),#Mail.Missions('failed',k);local act=Mail.Missions('active',k)
 local cnt=(T('OpMisCount','Completed [D]   /   Failed [F]'):gsub('%[D%]',tostring(nd)):gsub('%[F%]',tostring(nf)))
 line(ui,cnt,r.x+r.w-16-math.min(width(cnt),r.w*.4),y+2,r.w*.4,P.muted)
 local top=y+lh(UIFont.Medium)+10
 local left={x=r.x+12,y=top,w=math.min(420,math.floor(r.w*.36)),h=r.y+r.h-8-top}
 local pane={x=left.x+left.w+12,y=top,w=r.x+r.w-12-(left.x+left.w+12),h=left.h}
 PDA.Panel(ui,left.x,left.y,left.w,left.h,P.edge);PDA.Panel(ui,pane.x,pane.y,pane.w,pane.h,P.edge)
 -- ACTIVE / COMPLETED / FAILED
 local kh=math.max(28,lh()+12);local tw=math.floor((left.w-24-8)/3);local alert=Mail.MissionAlert(k)
 O.state.mtab=O.state.mtab or 'active'
 local tabs={{'active',T('MisActive','ACTIVE')..(#act>0 and ' ('..#act..')' or '')},{'done',T('MisCompleted','COMPLETED')},{'failed',T('MisFailed','FAILED')}}
 for i,tb in ipairs(tabs) do
  local tr={x=left.x+12+(i-1)*(tw+4),y=left.y+12,w=tw,h=kh}
  key(ui,tr,tb[2],O.state.mtab==tb[1],inside(mx,my,tr),tb[1]=='failed' and red or tb[1]=='done' and P.phosphor or (alert=='critical' and red or alert and sky or nil))
  hit(ui,tr,function() O.state.mtab=tb[1];O.state.sel=nil end,'mtab:'..tb[1])
 end
 local items=Mail.Missions(O.state.mtab,k)
 local sel=nil;for _,x in ipairs(items) do if x.mid==O.state.sel then sel=x end end
 if not sel then sel=items[1];O.state.sel=sel and sel.mid or nil end
 local ly=left.y+kh+22;local rh=math.floor(lh()*2+16);local bottom=left.y+left.h-8
 if #items==0 then
  local yy=ly+6;for _,ln in ipairs(wrap(T('MisNone','No missions here.'),left.w-30)) do line(ui,ln,left.x+14,yy,left.w-28,P.muted);yy=yy+lh()+3 end
 else
  local H=PRPGE_PDAHome
  local shown=H and H.ListView and H.ListView(ui,'ops_missions_'..(k and 'f_' or '')..O.state.mtab,items,left,ly,rh,bottom) or items
  for _,x in ipairs(shown) do
   if ly+rh>bottom+1 then break end
   local rr={x=left.x+10,y=ly,w=left.w-24,h=rh-4};local on=x.mid==O.state.sel
   local s,c=C.MissionStatus(x);local bg=on and P.buttonHover or P.row
   if k then local Sk=require 'PRPGE_Skin';Sk.Rounded(ui,rr.x,rr.y,rr.w,rr.h-2,8,on and P.buttonHover or inside(mx,my,rr) and P.button or P.screen,1);ui:drawRectBorder(rr.x,rr.y,rr.w,rr.h-2,on and .9 or .35,c[1],c[2],c[3])
   else ui:drawRect(rr.x,rr.y,rr.w,rr.h,on and .9 or inside(mx,my,rr) and .7 or .45,bg[1],bg[2],bg[3]);ui:drawRect(rr.x,rr.y,3,rr.h,1,c[1],c[2],c[3]) end
   local need=Mail.DeliveryNeed(x)
   glyph(ui,need and 'Parcel' or 'Contract',rr.x+6,rr.y+6,16,need and (Mail.StoryCritical(x.st,x.step) and red or sky) or c,.9)
   line(ui,Mail.StoryTitle(x.st),rr.x+26,rr.y+6,rr.w-34,P.text)
   line(ui,need and (T('MisDeliverTitle','Deliver: [ITEM]'):gsub('%[ITEM%]',Mail.ItemText(need))) or s,rr.x+26,rr.y+10+lh(),rr.w-34,need and (Mail.StoryCritical(x.st,x.step) and red or sky) or c)
   hit(ui,rr,function() O.state.sel=x.mid end,'opmission:'..tostring(x.mid))
   ly=ly+rh
  end
 end
 -- the chosen mission
 if not sel then
  local cy=pane.y+pane.h*.32;glyph(ui,'Contract',pane.x+pane.w/2-32,cy,64,P.muted);cy=cy+80
  for _,ln in ipairs(wrap(k and T('MisHintFac','Requests from the factions of this world arrive by mail. How you answer changes how each faction treats you.') or T('MisHint','Survivor missions arrive by mail.'),pane.w-80)) do line(ui,ln,pane.x+pane.w/2-math.min(width(ln),pane.w-80)/2,cy,pane.w-80,P.muted);cy=cy+lh()+3 end
 else
  local dh=O.DeliveryCard(ui,pane,sel,mx,my)
  C.MissionPane(ui,{x=pane.x,y=pane.y+dh,w=pane.w,h=pane.h-dh},mx,my,sel,O.OpenMission)
 end
 if Mail.status and now()-Mail.statusAt<4 and not O.state.confirm then line(ui,Mail.status,pane.x+16,pane.y+pane.h-math.max(28,lh()+12)-14-lh(),pane.w-32,Mail.statusOk and P.phosphor or red) end
 O.Confirm(ui,r,mx,my)
end
function O.Render(ui)
 ui._opHits={};ui._mailHits={};pageSync('jobs',function() TC.Sync(true) end)
 local mx,my=getMouseX()-ui:getAbsoluteX(),getMouseY()-ui:getAbsoluteY()
 local r={x=14,y=76,w=ui.width-28,h=ui.height-90}
 PDA.Panel(ui,r.x,r.y,r.w,r.h,P.edge)
 -- v0.10.104 (WIP): two views, the trader jobs and the survivor missions
 do
  local kh=math.max(28,lh()+12)
  local Mail=PRPGE_Mail;local nact=Mail and Mail.Missions and #Mail.Missions('active',false) or 0
  O.state.view=O.state.view or 'jobs'
  local views={{'jobs',T('OpTabJobs','TRADER JOBS')},{'missions',T('OpTabMissions','SURVIVOR MISSIONS')..(nact>0 and ' ('..nact..')' or '')}}
  -- 1.0.5: a third view, FACTION AFFAIRS
  -- A-LIFE: everything of Project A-Life in one view (PRPGE_PDAALife: contracts, faction requests, letters, journal)
  if O.state.view=='factions' or O.state.view=='contracts' then O.state.view='alife' end
  if O.FactionsOn() then local AL=PRPGE_PDAALife;local nb=AL and AL.Badge and AL.Badge() or 0;views[#views+1]={'alife',T('OpTabALife','A-LIFE')..(nb>0 and ' ('..nb..')' or '')}
  elseif O.state.view=='alife' then O.state.view='missions' end
  local kw=math.min(320,math.floor((r.w-32-8*(#views-1))/#views))
  for i,v in ipairs(views) do
   local kr={x=r.x+12+(i-1)*(kw+8),y=r.y+10,w=kw,h=kh}
   local fv=v[1]=='alife';local alert=Mail and Mail.MissionAlert and Mail.MissionAlert(fv)   -- v0.10.105: red only while a critical answer is due
   key(ui,kr,v[2],O.state.view==v[1],inside(mx,my,kr),(v[1]=='missions' or fv) and (alert=='critical' and red or alert and {.45,.80,1}) or nil)
   hit(ui,kr,function() O.state.view=v[1] end,'view:'..v[1])
  end
  r={x=r.x,y=r.y+kh+14,w=r.w,h=r.h-kh-14}
  if O.state.view=='missions' then O.Missions(ui,r,mx,my);return end
  if O.state.view=='alife' then local okA,AL=pcall(require,'PRPGE_PDAALife');if okA and AL then AL.Render(ui,r,mx,my,O) end;return end
 end
 local st=TC.state
 local y=r.y+12
 if not st then line(ui,T('MailConnecting','Connecting to SURVIVOR.NET...'),r.x+16,y+4,r.w-32,P.muted);return end
 local act=st.active or {}
 line(ui,T('OpActive','ACTIVE OPERATIONS')..'  '..#act..' / '..TD.MAX_ACTIVE,r.x+16,y,r.w*.6,P.accent,UIFont.Medium)
 local money=T('TrMoney','Your money')..': '..TC.Dollars(TC.Money());line(ui,money,r.x+r.w-16-width(money),y+2,r.w*.35,gold)
 y=y+lh(UIFont.Medium)+10
 -- Card: title, client, objective, progress bar, reward.
 local ch=lh(UIFont.Medium)+lh()*3+62
 if not TC.AnyUnlocked() then
  glyph(ui,'Contract',r.x+r.w/2-40,y+20,80,P.muted)
  local s=T('OpNoTraders','No trader yet. Unlock one in the skill tree (trader nodes, 1 skill point) to get jobs.')
  line(ui,s,r.x+r.w/2-math.min(width(s),r.w-40)/2,y+110,r.w-40,P.muted)
  return
 end
 for i=1,TD.MAX_ACTIVE do
  local m=act[i]
  local sh=m and ch or lh()+30
  local cr={x=r.x+12,y=y,w=r.w-24,h=sh-8}
  if m then card(ui,cr,m,mx,my,false)
  else
   Skin.Rounded(ui,cr.x,cr.y,cr.w,cr.h,8,P.screen,.6);ui:drawRectBorder(cr.x,cr.y,cr.w,cr.h,.25,P.muted[1],P.muted[2],P.muted[3])
   local s=T('OpFree','Free slot: ask a trader for work.');line(ui,s,cr.x+cr.w/2-math.min(width(s),cr.w-40)/2,cr.y+(cr.h-lh())/2,cr.w-40,P.muted)
  end
  y=y+sh
 end
 -- Offers waiting for an answer.
 y=y+4
 line(ui,T('OpOffers','JOBS OFFERED'),r.x+16,y,r.w*.3,amber)
 -- v0.10.60: offers arrive only by mail.
 line(ui,T('OpOffersByMail','Job offers arrive by mail from your traders.'),r.x+16+math.min(width(T('OpOffers','JOBS OFFERED')),r.w*.3)+16,y,r.w-48-math.min(width(T('OpOffers','JOBS OFFERED')),r.w*.3),P.muted,nil,.85)
 y=y+lh()+8
 local offers=TC.AllOffers()
 -- v0.10.69: a note at the foot of the page while a delivery / craft job is active.
 local rule=false;for _,m in ipairs(act) do if m.kind=='deliver' or m.kind=='craft' then rule=true end end
 local foot=rule and lh()+10 or 0
 if #offers==0 then line(ui,T('OpNoOffers','No offers. Talk to a trader in TRADERS > JOBS.'),r.x+16,y,r.w-32,P.muted)
 else
  for _,m in ipairs(offers) do
   if y+ch-20>r.y+r.h-8-foot then break end
   card(ui,{x=r.x+12,y=y,w=r.w-24,h=ch-20},m,mx,my,true);y=y+ch-12
  end
 end
 -- Confirmation over the page.
 local cf=O.state.confirm
 if cf then
  ui._opHits={}
  ui:drawRect(r.x+2,r.y+2,r.w-4,r.h-4,.82,P.screen[1],P.screen[2],P.screen[3])
  local bw=math.min(r.w-60,460);local bh=lh()*3+math.max(28,lh()+12)+64
  local box={x=r.x+(r.w-bw)/2,y=r.y+(r.h-bh)/2,w=bw,h=bh}
  PDA.Panel(ui,box.x,box.y,box.w,box.h,red);glyph(ui,'Danger',box.x+16,box.y+16,28,red)
  line(ui,cf.q,box.x+56,box.y+20,box.w-72,P.text)
  local kh=math.max(28,lh()+12);local kw=math.floor((box.w-40)/2);local ky=box.y+box.h-kh-16
  local yr={x=box.x+16,y=ky,w=kw,h=kh};local nr={x=box.x+24+kw,y=ky,w=kw,h=kh}
  key(ui,yr,cf.op=='Abandon' and T('OpAbandon','ABANDON') or T('ContactDecline','DECLINE'),false,inside(mx,my,yr),red)
  hit(ui,yr,function() O.state.confirm=nil;TC.Ask(cf.op,{mid=cf.mid}) end,'confirm_yes')
  key(ui,nr,T('MailCancel','CANCEL'),false,inside(mx,my,nr),P.muted);hit(ui,nr,function() O.state.confirm=nil end,'confirm_no')
 end
 if TC.status and now()-TC.statusAt<4 and not cf then
  line(ui,TC.status,r.x+16,r.y+r.h-lh()-8,r.w-32,TC.statusOk and P.phosphor or red)
 elseif rule and not cf then
  line(ui,T('OpHandInRule','Deliveries: the items must be in your inventory; favourites and equipped items do not count; supplies at 95% or more.'),r.x+16,r.y+r.h-lh()-8,r.w-32,P.muted,nil,.85)
 end
end
function O.Click(ui,x,y)
 for _,h in ipairs(ui._opHits or {}) do
  if inside(x,y,h.r) then PDA.Sound('Key');pcall(h.fn,ui);return true end
 end
 -- v0.10.106: the mission pane's keys (drawn by PRPGE_PDAContacts)
 if O.state.view=='missions' or O.state.view=='alife' then for _,h in ipairs(ui._mailHits or {}) do if inside(x,y,h.r) then PDA.Sound('Key');pcall(h.fn,ui);return true end end end
 return false
end
-- 1.0.8: the picker popup over the page; while it is open only its keys answer
local pickIcons={}
local pickCtx={P=P,line=line,key=key,lh=lh,inside=inside,red=red,skin=Skin,
 width=function(s,font) return tm():MeasureStringX(font or UIFont.Small,tostring(s))*ts() end,
 glyph=function(ui,name,x,y,s,c,a) if pickIcons[name]==nil then pickIcons[name]=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_Info'..name..'.png') or false end;local tex=pickIcons[name];if tex then ui:drawTextureScaled(tex,x,y,s,s,a or 1,c[1],c[2],c[3]) end end,
 icon=function(ui,full,x,y,s) local tex=TC.ItemIcon(full);if tex then TC.DrawIcon(ui,tex,x,y,s) end end,
 panel=function(ui,x,y,w,h) Skin.Rounded(ui,x,y,w,h,8,P.screen,.98);PDA.Panel(ui,x,y,w,h,P.edge) end}
local baseRender=O.Render
function O.Render(ui)
 baseRender(ui)
 local o=Pick.open;if not o or o.page~='ops' then return end
 ui._opHits={}
 local mx,my=getMouseX()-ui:getAbsoluteX(),getMouseY()-ui:getAbsoluteY()
 Pick.Draw(ui,{x=14,y=76,w=ui.width-28,h=ui.height-90},mx,my,pickCtx,function(r,fn,id) hit(ui,r,fn,id) end)
end
PRPGE_PDAOperations=O
return O
