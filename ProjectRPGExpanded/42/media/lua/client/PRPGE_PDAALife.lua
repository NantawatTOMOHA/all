-- Survivor PDA: Operations > A-LIFE. Everything of Project A-Life in one place (shown while that mod is active):
--   CONTRACTS  the jobs real A-Life people gave you in person (open / completed / failed), tracked on the HUD and map;
--   REQUESTS   the faction requests that come by mail (demands, help requests: answered by mail, 1.0.5);
--   MESSAGES   every letter from A-Life people (news, warnings, invitations, the contract mails, rewards to claim);
--   JOURNAL    what you did for whom, newest first, and how each group of your contracts sees you now.
-- A strip on top counts it all. Nothing is decided here (PRPGE_ALifeJobsServer, PRPGE_ALifeMailServer).
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local TC=require 'PRPGE_TradersClient'
local JC=require 'PRPGE_ALifeJobsClient'
local Sex=require 'PRPGE_ALifeSex'
local A={state={sub='contracts',msel=nil}}
local P=PDA.P
local red={1,.36,.30};local gold={1,.83,.40};local blue={.45,.78,1};local green={.40,.95,.55};local amber={1,.70,.26}
local T=TC.T
local function now() return (getTimestampMs and getTimestampMs() or 0)/1000 end
local function tm() return getTextManager() end
local function ts() return PDA.TextScale and PDA.TextScale() or 1 end
local function width(s,font) return tm():MeasureStringX(font or UIFont.Small,tostring(s))*ts() end
local function lh(font) return tm():MeasureStringY(font or UIFont.Small,'Ag')*ts() end
local function line(ui,s,x,y,maxW,c,font,a)
 s=tostring(s);if not maxW or maxW<8 then return end
 local w=width(s,font);local sc=w>maxW and maxW/math.max(1,w) or 1
 if sc<.85 then while #s>1 and width(s..'...',font)*.85>maxW do s=s:sub(1,#s-1);while #s>1 and s:byte(#s)>=128 and s:byte(#s)<192 do s=s:sub(1,#s-1) end end;s=s..'...';w=width(s,font);sc=math.min(1,maxW/math.max(1,w)) end
 ui:drawTextZoomed(s,x,y,sc*ts(),c[1],c[2],c[3],a or 1,font or UIFont.Small)
end
local Words=require 'PRPGE_Words'
local wraps,nwraps={},0
local function wrap(s,maxW,font)
 s=tostring(s);local k=s..'|'..math.floor(maxW)..'|'..tostring(font)..'|'..ts();if wraps[k] then return wraps[k] end
 local out,cur={},''
 for para in (s..'\n'):gmatch('([^\n]*)\n') do
  cur='';local ws,js=Words.Split(para)
  for i,w in ipairs(ws) do local t=cur=='' and w or (cur..js[i]);if width(t,font)>maxW and cur~='' then out[#out+1]=cur;cur=w else cur=t end end
  out[#out+1]=cur
 end
 if nwraps>200 then wraps,nwraps={},0 end;wraps[k]=out;nwraps=nwraps+1;return out
end
local function inside(x,y,r) return r and x>=r.x and y>=r.y and x<r.x+r.w and y<r.y+r.h end
local icons={}
local function glyph(ui,name,x,y,s,c,a)
 if icons[name]==nil then icons[name]=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_Info'..tostring(name)..'.png') or false end
 if icons[name] then ui:drawTextureScaled(icons[name],x,y,s,s,a or 1,c[1],c[2],c[3]) end
end
local function hit(ui,r,fn) ui._opHits=ui._opHits or {};ui._opHits[#ui._opHits+1]={r=r,fn=fn} end
local function key(ui,r,label,on,c,mx,my,fn)
 local hov=inside(mx,my,r);c=c or P.accent
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,6,on and {c[1]*.22,c[2]*.22,c[3]*.22} or hov and P.button or P.screen,1)
 ui:drawRectBorder(r.x,r.y,r.w,r.h,on and .95 or hov and .8 or .4,c[1],c[2],c[3])
 local w=math.min(width(label),r.w-10);line(ui,label,r.x+(r.w-w)/2,r.y+(r.h-lh())/2,r.w-10,on and c or P.text)
 if fn then hit(ui,r,fn) end
end
local function pill(ui,x,y,s,c) local w=width(s)+14;Skin.Rounded(ui,x,y,w,lh()+4,(lh()+4)/2,{c[1]*.2,c[2]*.2,c[3]*.2},1);line(ui,s,x+7,y+2,w-10,c);return w end
local function fill(s,v) return Sex.Fill(s,v) end   -- [NAME] and the {N:his|her} forms
local function Mail() return PRPGE_Mail end
----------------------------------------------------------------------------
-- What is there
----------------------------------------------------------------------------
local function openJob(j) return j.st=='invited' or j.st=='offered' or j.st=='active' or j.st=='ready' end
-- a key that asks once more before it acts (a second click within 4 s)
A.sure={}
local function sure(ui,id,r,label,again,c,mx,my,fn)
 local t=(getTimestampMs and getTimestampMs() or 0)/1000
 local s=A.sure[id];if s and (t-s>4 or t<s) then A.sure[id]=nil;s=nil end
 key(ui,r,s and again or label,s~=nil,c,mx,my,function() if A.sure[id] then A.sure[id]=nil;fn() else A.sure={};A.sure[id]=t end end)
end
A.Sure=sure
-- a letter that can go: not pinned, no reward to claim, not a story mission still running
function A.CanDelete(m) local M=Mail();return type(m)=='table' and not m.pin and not (M and M.HasGift and M.HasGift(m)) and not (M and M.Locked and M.Locked(m)) end
function A.Delete(m)
 local M=Mail();if not (M and A.CanDelete(m)) then return false end
 M.Delete(m,'inbox');for i,x in ipairs(M.inbox or {}) do if x==m then table.remove(M.inbox,i);break end end
 if A.state.msel==m.id then A.state.msel=nil end
 return true
end
-- every read A-Life letter that can go (at most 60 per click: one request each)
function A.DeleteRead() local n=0;for _,m in ipairs(A.Letters()) do if n>=60 then break end;if m.r and A.Delete(m) then n=n+1 end end;return n end
-- finished contracts out of the list (the server keeps each group's counts)
function A.Clean(what) return JC.Ask('Clean',{what=what or 'closed'}) end
function A.Letters()
 local M=Mail();local out={};if not (M and M.inbox) then return out end
 for i=#M.inbox,1,-1 do local m=M.inbox[i]
  if type(m)=='table' and (m.sys=='ALife' or m.sys=='ALifeJob' or (m.st and M.IsFaction and M.IsFaction(m))) then out[#out+1]=m end
 end
 return out
end
function A.Counts()
 local c={open=0,done=0,failed=0,earned=0,req=0,unread=0}
 for _,j in ipairs(JC.state.jobs or {}) do
  if openJob(j) then c.open=c.open+1 elseif j.st=='done' then c.done=c.done+1;c.earned=c.earned+(tonumber(j.pay) or 0) elseif j.st=='failed' then c.failed=c.failed+1 end
 end
 local M=Mail();if M and M.Missions then c.req=#M.Missions('active',true) end
 for _,m in ipairs(A.Letters()) do if not m.r then c.unread=c.unread+1 end end
 return c
end
-- the number on the Operations key: open contracts + open requests + unread letters
function A.Badge() local c=A.Counts();return c.open+c.req+c.unread end
----------------------------------------------------------------------------
-- MESSAGES: every letter from A-Life people
----------------------------------------------------------------------------
function A.Messages(ui,r,mx,my)
 local M=Mail();if not M then return end
 local list=A.Letters()
 local lw=math.floor(r.w*.40);local L={x=r.x+10,y=r.y+8,w=lw,h=r.h-16};local R={x=L.x+lw+10,y=L.y,w=r.x+r.w-10-(L.x+lw+10),h=L.h}
 if #list==0 then
  glyph(ui,'Mail',r.x+r.w/2-36,r.y+40,72,P.muted)
  for i,s in ipairs(wrap(T('ALJA_nomail','No letters from the people of this world yet. Friendly groups write when they trust you; contracts start with a letter too.'),r.w*.6)) do local w=math.min(width(s),r.w*.6);line(ui,s,r.x+r.w/2-w/2,r.y+130+(i-1)*(lh()+4),r.w*.6,P.muted) end
  return
 end
 local sel=nil;for _,m in ipairs(list) do if m.id==A.state.msel then sel=m end end
 if not sel then sel=list[1];A.state.msel=sel.id end
 local nr=0;for _,m in ipairs(list) do if m.r and A.CanDelete(m) then nr=nr+1 end end
 if nr>0 then
  local kh=lh()+12;sure(ui,'delread',{x=L.x,y=L.y,w=L.w-12,h=kh},T('ALJA_delread','DELETE READ')..' ('..nr..')',T('ALJA_delreadsure','DELETE READ? (click again)'),red,mx,my,function() A.DeleteRead() end)
  L={x=L.x,y=L.y+kh+8,w=L.w,h=L.h-kh-8}
 end
 local rh=lh()*2+20;local H=PRPGE_PDAHome
 local shown=H and H.ListView and H.ListView(ui,'alife_letters',list,L,L.y,rh+6,L.y+L.h) or list
 local y=L.y
 for _,m in ipairs(shown) do
  if y+rh>L.y+L.h then break end
  local rr={x=L.x,y=y,w=L.w-12,h=rh};local on=m.id==A.state.msel
  local c=(m.sys=='ALifeJob' and blue) or (m.k=='warn' and amber) or (m.k=='threat' and red) or P.accent
  Skin.Rounded(ui,rr.x,rr.y,rr.w,rr.h,8,on and P.buttonHover or inside(mx,my,rr) and P.button or P.screen,1)
  ui:drawRectBorder(rr.x,rr.y,rr.w,rr.h,on and .9 or .35,c[1],c[2],c[3])
  local is=rh-18;glyph(ui,M.Glyph and M.Glyph(m) or 'Mail',rr.x+9,rr.y+9,is,c)
  local tx=rr.x+is+18;local tw=rr.w-is-26
  if not m.r then Skin.Rounded(ui,rr.x+rr.w-14,rr.y+8,7,7,3.5,gold,1) end
  if M.HasGift and M.HasGift(m) then glyph(ui,'Coin',rr.x+rr.w-34,rr.y+rr.h-lh()-8,lh(),gold) end
  line(ui,M.Subject(m),tx,rr.y+6,tw-20,m.r and P.text or {1,.97,.90})
  line(ui,tostring(M.From(m))..'   '..tostring(M.When(m)),tx,rr.y+10+lh(),tw-36,P.muted)
  local id=m.id;hit(ui,rr,function() A.state.msel=id;M.MarkRead(m) end)
  y=y+rh+6
 end
 -- the letter
 if sel and not sel.r then M.MarkRead(sel) end
 PDA.Panel(ui,R.x,R.y,R.w,R.h,P.edge)
 local x0=R.x+16;local w0=R.w-32;y=R.y+12
 line(ui,M.Subject(sel),x0,y,w0,P.accent,UIFont.Medium);y=y+lh(UIFont.Medium)+8
 line(ui,T('ALJP_from','From')..': '..tostring(M.From(sel)),x0,y,w0*.65,P.text);local wh=M.When(sel);line(ui,wh,R.x+R.w-16-math.min(width(wh),w0*.3),y,w0*.3,P.muted);y=y+lh()+10
 ui:drawRect(x0,y,w0,1,.4,P.edge[1],P.edge[2],P.edge[3]);y=y+10
 local bottom=R.y+R.h-lh()-34
 for _,s in ipairs(wrap(M.Body(sel),w0)) do if y+lh()>bottom then break end;line(ui,s,x0,y,w0,P.text);y=y+lh()+3 end
 local ky=R.y+R.h-16-lh()-14
 if M.HasGift and M.HasGift(sel) then key(ui,{x=x0,y=ky,w=170,h=lh()+14},T('ALJA_claim','CLAIM REWARD'),true,gold,mx,my,function() M.Claim(sel) end) end
 if A.CanDelete(sel) then local dx=(M.HasGift and M.HasGift(sel)) and x0+180 or x0;local m0=sel;sure(ui,'del',{x=dx,y=ky,w=150,h=lh()+14},T('ALJA_del','DELETE'),T('ALJA_delsure','DELETE?'),red,mx,my,function() A.Delete(m0) end) end
 key(ui,{x=R.x+R.w-16-200,y=ky,w=200,h=lh()+14},T('ALJA_openmail','OPEN IN CONTACTS'),false,blue,mx,my,function() local C=PRPGE_PDAContacts;if C and C.Open then C.Open(sel);PDA.Tab='contacts' end end)
end
----------------------------------------------------------------------------
-- JOURNAL: what happened, and how the groups see you
----------------------------------------------------------------------------
A.LOGICON={invite='Mail',meet='Smile',accept='Contract',decline='Reset',ready='Pin',paid='Coin',fail='Danger',lapse='Timer',cleared='Kills'}
A.LOGCOL={invite=blue,meet=P.accent,accept=P.accent,decline=P.muted,ready=green,paid=gold,fail=red,lapse=P.muted,cleared=green}
A.STCOL={friendly=green,neutral=blue,careful=amber,wary=amber,hostile=red}
function A.Journal(ui,r,mx,my)
 local jobs=JC.state.jobs or {};local V=PRPGE_PDAContracts;local M=Mail()
 local lw=math.floor(r.w*.34);local L={x=r.x+10,y=r.y+8,w=lw,h=r.h-16};local R={x=L.x+lw+10,y=L.y,w=r.x+r.w-10-(L.x+lw+10),h=L.h}
 -- how they see you
 PDA.Panel(ui,L.x,L.y,L.w,L.h,P.edge)
 local y=L.y+12;line(ui,T('ALJA_standing','HOW THEY SEE YOU'),L.x+14,y,L.w-28,P.accent,UIFont.Medium);y=y+lh(UIFont.Medium)+10
 local fac=JC.state.fac or {}
 if #fac==0 then for _,s in ipairs(wrap(T('ALJA_nofac','The groups you work for will show here.'),L.w-28)) do line(ui,s,L.x+14,y,L.w-28,P.muted);y=y+lh()+3 end end
 for _,f in ipairs(fac) do
  local ch=lh()*2+22;if y+ch>L.y+L.h-8 then break end
  local c=A.STCOL[f.st] or blue
  Skin.Rounded(ui,L.x+10,y,L.w-20,ch,8,P.screen,1);ui:drawRectBorder(L.x+10,y,L.w-20,ch,.5,c[1],c[2],c[3])
  line(ui,f.name or f.id,L.x+20,y+6,L.w*.55,P.text)
  local st=T('ALJF_st_'..tostring(f.st),tostring(f.st));local sw=width(st)+14;pill(ui,L.x+L.w-20-sw,y+5,st,c)
  line(ui,fill(T('ALJA_facjobs','Jobs [A]   done [D]   failed [F]'),{A=f.asked or 0,D=f.done or 0,F=f.failed or 0}),L.x+20,y+10+lh(),L.w-40,P.muted)
  y=y+ch+6
 end
 -- what happened
 PDA.Panel(ui,R.x,R.y,R.w,R.h,P.edge)
 y=R.y+12;line(ui,T('ALJA_journal','JOURNAL'),R.x+14,y,R.w*.5,P.accent,UIFont.Medium)
 local nc=0;for _,j in ipairs(jobs) do if not openJob(j) then nc=nc+1 end end
 if nc>0 then local kw=math.min(260,R.w*.45);sure(ui,'jclean',{x=R.x+R.w-14-kw,y=y-4,w=kw,h=lh()+12},T('ALJA_cleanall','CLEAR FINISHED')..' ('..nc..')',T('ALJA_cleansure','CLEAR? (click again)'),red,mx,my,function() A.Clean('closed') end) end
 y=y+lh(UIFont.Medium)+10
 local ev={}
 for _,j in ipairs(jobs) do for _,e in ipairs(j.log or {}) do ev[#ev+1]={h=tonumber(e.h) or 0,e=e.e,w=e.w,j=j} end end
 table.sort(ev,function(a,b) if a.h~=b.h then return a.h>b.h end;return (a.j.id or 0)>(b.j.id or 0) end)
 if #ev==0 then for _,s in ipairs(wrap(T('ALJA_noev','Nothing yet. Your first contract starts with a letter.'),R.w-28)) do line(ui,s,R.x+14,y,R.w-28,P.muted);y=y+lh()+3 end end
 local rh=lh()+14
 for _,e in ipairs(ev) do
  if y+rh>R.y+R.h-8 then break end
  local j=e.j;local c=A.LOGCOL[e.e] or P.accent
  local v={_N=j.giver and j.giver.fem,_T=j.target and j.target.fem,_P=Sex.Player(),NAME=j.giver and j.giver.name or '?',GROUP=j.giver and j.giver.fn or '',JOB=V and V.Title and V.Title(j) or tostring(j.kind),MONEY='$'..tostring(j.pay or 0),WHY=e.w and T('ALJP_why_'..e.w,e.w) or ''}
  local when=M and M.When and M.When({h=e.h}) or ''
  line(ui,when,R.x+14,y+5,R.w*.20,P.muted)
  local ix=R.x+14+R.w*.21;glyph(ui,A.LOGICON[e.e] or 'Contract',ix,y+3,lh()+4,c)
  line(ui,fill(T('ALJL_'..tostring(e.e),tostring(e.e)),v),ix+lh()+12,y+5,R.x+R.w-14-(ix+lh()+12),e.e=='fail' and red or P.text)
  ui:drawRect(R.x+14,y+rh-1,R.w-28,1,.15,P.edge[1],P.edge[2],P.edge[3])
  y=y+rh
 end
end
----------------------------------------------------------------------------
-- The page
----------------------------------------------------------------------------
A.SUBS={{'contracts','ALJA_contracts','CONTRACTS','Contract'},{'requests','ALJA_requests','REQUESTS','Radar'},{'messages','ALJA_messages','MESSAGES','Mail'},{'journal','ALJA_journalTab','JOURNAL','Calendar'}}
function A.Render(ui,r,mx,my,O)
 JC.Sync(false)
 local c=A.Counts();local kh=math.max(30,lh()+14)
 -- the sub views
 local n=#A.SUBS;local stripW=math.floor(r.w*.30);local kw=math.floor((r.w-24-stripW-8*n)/n)
 for i,s in ipairs(A.SUBS) do
  local kr={x=r.x+12+(i-1)*(kw+8),y=r.y+4,w=kw,h=kh};local on=A.state.sub==s[1]
  local badge=(s[1]=='contracts' and c.open) or (s[1]=='requests' and c.req) or (s[1]=='messages' and c.unread) or 0
  local lab=T(s[2],s[3])..(badge>0 and ' ('..badge..')' or '')
  local col=(s[1]=='requests' and PRPGE_Mail and PRPGE_Mail.MissionAlert and PRPGE_Mail.MissionAlert(true)=='critical') and red or (s[1]=='messages' and c.unread>0) and gold or P.accent
  local hov=inside(mx,my,kr)
  Skin.Rounded(ui,kr.x,kr.y,kr.w,kr.h,6,on and {col[1]*.22,col[2]*.22,col[3]*.22} or hov and P.button or P.screen,1)
  ui:drawRectBorder(kr.x,kr.y,kr.w,kr.h,on and .95 or hov and .8 or .4,col[1],col[2],col[3])
  local is=kh-12;local w=math.min(width(lab),kr.w-is-22);local x0=kr.x+(kr.w-w-is-8)/2
  glyph(ui,s[4],x0,kr.y+6,is,on and col or P.muted);line(ui,lab,x0+is+8,kr.y+(kh-lh())/2,kr.w-is-22,on and col or P.text)
  local id=s[1];hit(ui,kr,function() A.state.sub=id;PDA.Sound('Key') end)
 end
 -- the strip: done, failed, earned
 local sx=r.x+r.w-12-stripW;local sr={x=sx,y=r.y+4,w=stripW,h=kh}
 Skin.Rounded(ui,sr.x,sr.y,sr.w,sr.h,6,P.screen,1);ui:drawRectBorder(sr.x,sr.y,sr.w,sr.h,.35,P.edge[1],P.edge[2],P.edge[3])
 local parts={{'Pin',T('ALJA_done','Done')..' '..c.done,green},{'Danger',T('ALJA_failed','Failed')..' '..c.failed,red},{'Coin','$'..c.earned,gold}}
 local pw=(sr.w-12)/3
 for i,p in ipairs(parts) do local px=sr.x+6+(i-1)*pw;glyph(ui,p[1],px+4,sr.y+(kh-lh())/2-1,lh()+2,p[3]);line(ui,p[2],px+lh()+10,sr.y+(kh-lh())/2,pw-lh()-14,p[3]) end
 local body={x=r.x,y=r.y+kh+10,w=r.w,h=r.h-kh-10}
 if A.state.sub=='requests' and O and O.Missions then O.Missions(ui,body,mx,my,true);return end
 if A.state.sub=='messages' then A.Messages(ui,body,mx,my);return end
 if A.state.sub=='journal' then A.Journal(ui,body,mx,my);return end
 local V=PRPGE_PDAContracts;if V and V.Render then V.Render(ui,body,mx,my) end
end
PRPGE_PDAALife=A
return A
