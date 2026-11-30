local Words=require 'PRPGE_Words'   -- 1.0.1: Chinese line breaks
-- v0.10.53: PDA "Contacts" tab - SURVIVOR.NET mail between the survivors of the
-- server. Left: INBOX / SENT / CONTACTS and their list. Right: the open mail,
-- the chosen contact or the compose form. Typing uses two vanilla text boxes,
-- top-level and placed over the page every frame (B42 draws the PDA's own
-- drawing over its children, so they cannot be children of the PDA).
-- v0.10.54: CONTACTS is a private book with 3D portraits (online first, offline
-- ones with interference and OFFLINE); contacts are added face to face (+ ADD
-- CONTACT lists who is near, they accept on their PDA); sending plays an
-- envelope animation and then the result.
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
require 'ISUI/ISTextEntryBox'
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local Mail=require 'PRPGE_MailClient'
local Faces=require 'PRPGE_ContactPortrait'
require 'PRPGE_ContactAlert'
local C={state={folder='inbox',mode='none',sel=nil,contact=nil,compose=nil}}
local P=PDA.P
local amber={1,.70,.26};local red={1,.36,.30};local gold={1,.83,.40}   -- v0.10.88: gold for gifts
local sky={.45,.80,1}   -- v0.10.105: survivor missions in progress (red only while a critical one waits for your answer)
local function clamp(v,a,b) return math.max(a,math.min(b,v)) end
local function now() return (getTimestampMs and getTimestampMs() or 0)/1000 end
local function tm() return getTextManager() end
local function ts() return PDA.TextScale and PDA.TextScale() or 1 end
local function width(s,font) return tm():MeasureStringX(font or UIFont.Small,tostring(s))*ts() end
local function lh(font) return tm():MeasureStringY(font or UIFont.Small,'Ag')*ts() end
local function T(key,fallback)
 local ok,s=pcall(getText,'UI_PRPGE_'..key);if ok and type(s)=='string' and s~='UI_PRPGE_'..key then return s end;return fallback
end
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
local function wrapLines(s,maxW,font)
 local out={}
 for para in (tostring(s)..'\n'):gmatch('([^\n]*)\n') do
  local cur=''
  local ws,js=Words.Split(para)
  for i,word in ipairs(ws) do
   local cand=cur=='' and word or cur..js[i]
   if cur~='' and width(cand,font)>maxW then out[#out+1]=cur;cur=word else cur=cand end
  end
  out[#out+1]=cur
 end
 return out
end
local icons={}
local function glyph(ui,name,x,y,s,c,a)
 if icons[name]==nil then icons[name]=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_Info'..name..'.png') or false end
 if icons[name] then ui:drawTextureScaled(icons[name],x,y,s,s,a or 1,c[1],c[2],c[3]) end
end
local function key(ui,r,label,active,hover,c,disabled)
 c=disabled and P.muted or c or P.accent
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,6,active and P.buttonHover or hover and not disabled and P.button or P.screen,1)
 ui:drawRectBorder(r.x,r.y,r.w,r.h,disabled and .2 or active and .95 or hover and .7 or .35,c[1],c[2],c[3])
 if active then ui:drawRect(r.x+4,r.y+r.h-3,r.w-8,2,1,c[1],c[2],c[3]) end
 local w=math.min(width(label),r.w-8)
 line(ui,label,r.x+(r.w-w)/2,r.y+(r.h-lh())/2,r.w-8,disabled and P.muted or active and P.text or c,nil,disabled and .5 or 1)
end
local function hit(ui,r,fn,id) ui._mailHits[#ui._mailHits+1]={r=r,fn=fn,id=id} end
local function home() local ok,H=pcall(require,'PRPGE_PDAHome');return ok and type(H)=='table' and H or nil end
local function isAdmin() local ok,S=pcall(require,'PRPGE_PDASettings');return ok and type(S)=='table' and S.IsAdmin and S.IsAdmin()==true end
----------------------------------------------------------------------------
-- Text boxes (subject, body).
----------------------------------------------------------------------------
C.fields={}
local STALE=.25
local function field(id,multi,maxLen)
 local e=C.fields[id];if e then return e end
 local ok=pcall(function()
  e=ISTextEntryBox:new('',0,0,120,24);e:initialise();e:instantiate()
  e.keepOnScreen=false;e.background=true
  e.backgroundColor={r=P.well[1],g=P.well[2],b=P.well[3],a=1};e.borderColor={r=P.edge[1],g=P.edge[2],b=P.edge[3],a=1}
  if multi and e.setMultipleLine then e:setMultipleLine(true);if e.setMaxLines then e:setMaxLines(14) end end
  if maxLen and e.setMaxTextLength then e:setMaxTextLength(maxLen) end
  local pre=e.prerender
  e.prerender=function(self,...)
   -- The page stopped placing it (closed, other tab, other view): hide at once.
   if now()-(self._placedAt or -100)>STALE then self:setVisible(false);if self.unfocus then pcall(self.unfocus,self) end;return end
   if pre then return pre(self,...) end
  end
  e:addToUIManager();e:setVisible(false)
 end)
 if not ok then e=nil end
 C.fields[id]=e;return e
end
local function place(e,owner,r)
 if not e then return end
 e._placedAt=now();e._owner=owner
 local ax,ay=owner:getAbsoluteX()+r.x,owner:getAbsoluteY()+r.y
 -- Size before position (vanilla setX/setY clamp with the current size).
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
 e._rect=r
end
local function text(e) if not e then return '' end;local ok,s=pcall(function() return e:getText() end);return ok and tostring(s or '') or '' end
local function setText(e,s) if e then pcall(function() e:setText(s or '') end) end end
function C.Hide()
 for _,e in pairs(C.fields) do if e:isVisible() then e:setVisible(false) end;e._placedAt=-100 end
end
function C.Destroy()
 for id,e in pairs(C.fields) do pcall(function() e:setVisible(false);e:removeFromUIManager() end);C.fields[id]=nil end
end
----------------------------------------------------------------------------
-- Actions.
----------------------------------------------------------------------------
local st=C.state
function C.Compose(to,subject,body,name)
 st.mode='compose';st.compose={to=to,announce=false};st.anim=nil
 setText(field('to',false,40),name or '')
 setText(field('subject',false,Mail.SUBJECT or 60),subject or '');setText(field('body',true,Mail.BODY or 600),body or '')
end
function C.Reply(m)
 local s=Mail.Subject(m);if s:sub(1,3)~='RE:' then s='RE: '..s end
 -- A contact: to them. Not a contact (external mail): back by their name.
 if Mail.IsContact(m.f) then C.Compose(m.f,s:sub(1,60),'') else C.Compose(nil,s:sub(1,60),'',m.fn) end
end
local function selected()
 local list=st.folder=='sent' and Mail.sent or Mail.inbox
 for _,m in ipairs(list) do if m.id==st.sel then return m end end
end
function C.Open(m)
 st.sel=m.id;st.mode='read'
 if st.folder~='sent' then Mail.MarkRead(m) end
end
-- v0.10.54: sending plays the envelope animation; the result follows it.
C.SEND_MIN=1.6;C.SEND_HOLD=2.2;C.SEND_TIMEOUT=8
function C.SendNow()
 local c=st.compose;if not c then return end
 local s,b=text(C.fields.subject),text(C.fields.body)
 if c.announce then Mail.Announce(s,b)
 elseif c.to and c.to~='' then Mail.Send(c.to,s,b)   -- v0.10.89: no gifts between survivors
 else
  -- No contact chosen: the written character name (external mail).
  local name=text(C.fields.to):gsub('^%s+',''):gsub('%s+$','')
  if name=='' then Mail.SetStatus(T('MailNoRecipient','Choose a contact first.'),false);PDA.Sound('Deny');return end
  c.name=name;Mail.SendByName(name,s,b)
 end
 st.anim={t0=now(),op=c.announce and 'Announce' or 'Send',to=c.announce and T('MailEveryone','EVERY SURVIVOR') or (c.to and c.to~='' and Mail.NameOf(c.to)) or c.name}
 C.Hide();PDA.Sound('MailSend')
end
-- Sending -> result (after a minimum time, so the animation always plays) -> done.
local function animStep()
 local a=st.anim;if not a then return end
 local t=now()
 if not a.result then
  local r=Mail.lastResult
  if r and r.at>=a.t0 and r.op==a.op and t-a.t0>=C.SEND_MIN then
   a.result={ok=r.ok,code=r.code,at=t};PDA.Sound(r.ok and 'MailSent' or 'Deny')
  elseif t-a.t0>=C.SEND_TIMEOUT then
   a.result={ok=false,code='Timeout',at=t};PDA.Sound('Deny')
  end
 elseif t-a.result.at>=C.SEND_HOLD then
  local ok=a.result.ok;st.anim=nil
  if ok then st.mode='none';st.compose=nil end -- a failed mail goes back to the form
 end
end
C.AnimStep=animStep
function C.AddMode() st.mode='add';st.folder='contacts';Mail.Scan(true) end
-- A question over the right pane (YES runs fn, NO closes it).
function C.Confirm(question,yes,fn) st.confirm={q=question,yes=yes,fn=fn,mode=st.mode,sel=st.sel,contact=st.contact} end
----------------------------------------------------------------------------
-- Drawing.
----------------------------------------------------------------------------
local function rowsFor(folder)
 if folder=='contacts' then
  local out={}
  for _,r in ipairs(Mail.requests) do out[#out+1]={req=true,u=r.u,n=r.n,look=r.look,on=true} end
  for _,c in ipairs(Mail.contacts) do if c.on then out[#out+1]=c end end
  for _,c in ipairs(Mail.contacts) do if not c.on then out[#out+1]=c end end
  return out
 end
 local src=folder=='sent' and Mail.sent or Mail.inbox;local out,rest={},{}
 -- newest first; v0.10.88: pinned mails on top
 for i=#src,1,-1 do local m=src[i];if not Mail.Shown or Mail.Shown(m) then if m.pin then out[#out+1]=m else rest[#rest+1]=m end end end
 for _,m in ipairs(rest) do out[#out+1]=m end
 return out
end
local function offlineText() return T('MailOffline','OFFLINE') end
local function contactRow(ui,r,it,mx,my)
 local face={x=r.x+6,y=r.y+4,w=math.floor((r.h-8)*.78),h=r.h-8}
 ui:drawRect(face.x,face.y,face.w,face.h,1,P.well[1],P.well[2],P.well[3])
 ui:drawRectBorder(face.x,face.y,face.w,face.h,.5,it.on and P.phosphor[1] or red[1],it.on and P.phosphor[2] or red[2],it.on and P.phosphor[3] or red[3])
 local shown=Faces.Place('row:'..tostring(it.u),ui,face.x+1,face.y+1,face.w-2,face.h-2,it,nil)
 if not shown then glyph(ui,'Profession',face.x+4,face.y+(face.h-face.w+8)/2,face.w-8,it.on and P.muted or red,.7) end
 local tx=face.x+face.w+10;local tw=r.x+r.w-tx-8
 if it.req then
  line(ui,it.n or it.u,tx,r.y+6,tw,P.text)
  line(ui,T('ContactRequestShort','wants to add you'),tx,r.y+8+lh(),tw,amber,nil,.9)
  local bw=math.floor((tw-6)/2);local by=r.y+r.h-lh()-14
  local ar={x=tx,y=by,w=bw,h=lh()+8};local dr={x=tx+bw+6,y=by,w=bw,h=lh()+8}
  key(ui,ar,T('ContactAccept','ACCEPT'),false,inside(mx,my,ar));hit(ui,ar,function() Mail.Answer(it.u,true) end,'accept:'..tostring(it.u))
  key(ui,dr,T('ContactDecline','DECLINE'),false,inside(mx,my,dr),red);hit(ui,dr,function() Mail.Answer(it.u,false) end,'decline:'..tostring(it.u))
  return
 end
 local blocked=Mail.IsBlocked(it.u)
 line(ui,it.n or it.u,tx,r.y+8,tw,blocked and P.muted or it.on and P.text or P.muted)
 local status=blocked and T('MailBlockedTag','BLOCKED') or it.on and T('MailOnline','ONLINE') or offlineText()
 if it.on then Skin.Rounded(ui,tx,r.y+16+lh(),8,8,4,P.phosphor,1) end
 line(ui,status,tx+(it.on and 12 or 0),r.y+12+lh(),tw-12,blocked and red or it.on and P.phosphor or red,nil,.9)
 -- Composing: a click picks the recipient; else it opens the contact.
 hit(ui,r,function()
  if st.mode=='compose' and st.compose and not st.anim then st.compose.to=it.u;st.compose.announce=false
  else st.contact=it.u;st.mode='contact' end
 end,'contact:'..tostring(it.u))
end
local function drawList(ui,area,y,bottom,mx,my)
 local H=home();local items=rowsFor(st.folder)
 local rh=st.folder=='contacts' and math.max(64,math.floor(lh()*2+30)) or math.floor(lh()*2+16)
 if #items==0 then
  local msg=st.folder=='contacts' and (Mail.Single() and T('ContactSingle','Single player: contacts are added face to face in multiplayer.') or T('ContactNone','No contacts yet. Stand near a survivor and use + ADD CONTACT.')) or T('MailEmpty','No mail.')
  local yy=y+10;for _,ln in ipairs(wrapLines(msg,area.w-30)) do line(ui,ln,area.x+14,yy,area.w-28,P.muted);yy=yy+lh()+3 end
  return
 end
 local shown=H and H.ListView and H.ListView(ui,'mail_'..st.folder,items,area,y,rh,bottom) or items
 for _,it in ipairs(shown) do
  if y+rh>bottom+1 then break end
  local r={x=area.x+10,y=y,w=area.w-24,h=rh-4}
  local sel=(st.folder=='contacts' and st.mode=='contact' and st.contact==it.u and not it.req) or (st.folder~='contacts' and st.mode=='read' and st.sel==it.id)
  local hov=inside(mx,my,r)
  local bg=it.req and {.16,.11,.03} or sel and P.buttonHover or P.row
  ui:drawRect(r.x,r.y,r.w,r.h,sel and .9 or hov and .7 or .45,bg[1],bg[2],bg[3])
  if sel or it.req then local c=it.req and amber or P.accent;ui:drawRect(r.x,r.y,3,r.h,1,c[1],c[2],c[3]) end
  if st.folder=='contacts' then contactRow(ui,r,it,mx,my)
  else
   local tx=r.x+26;local tw=r.w-34
   local unread=st.folder~='sent' and not it.r
   if unread then Skin.Rounded(ui,r.x+9,r.y+8,9,9,4,amber,1) end
   local gl=Mail.Glyph and Mail.Glyph(it) or (it.sys and 'Server')
   if gl then glyph(ui,gl,r.x+6,r.y+r.h-20,16,it.fx=='glitch' and red or P.accent,.9) end
   local who=st.folder=='sent' and (T('MailTo','To')..': '..tostring(it.tn or it.to)) or Mail.From(it)
   local when=Mail.When(it);local ww=width(when)
   -- v0.10.54: external mail (written name, not a contact) is marked.
   if it.ext then
    local tag=T('MailExternalTag','NOT VERIFIED');local tgw=math.min(width(tag)+10,(tw-ww)*.5)
    Skin.Rounded(ui,r.x+r.w-ww-tgw-14,r.y+4,tgw,lh()+4,3,{.20,.12,.03},1)
    line(ui,tag,r.x+r.w-ww-tgw-9,r.y+6,tgw-10,amber,nil,.8);ww=ww+tgw+8
   end
   line(ui,who,tx,r.y+6,tw-ww-8,unread and P.text or P.muted)
   line(ui,when,r.x+r.w-ww-6,r.y+6,ww,P.muted,nil,.8)
   -- v0.10.88: the pin key (bottom right of the row): one click pins / unpins.
   local ps=math.floor(lh()+8);local pr={x=r.x+r.w-ps-4,y=r.y+r.h-ps-2,w=ps,h=ps};local phov=inside(mx,my,pr)
   if it.pin then ui:drawRect(r.x,r.y,3,r.h,1,amber[1],amber[2],amber[3]) end
   if it.pin or phov then Skin.Rounded(ui,pr.x,pr.y,pr.w,pr.h,4,phov and P.buttonHover or P.screen,1) end
   glyph(ui,'Pin',pr.x+3,pr.y+3,ps-6,it.pin and amber or P.muted,it.pin and 1 or phov and .9 or .35)
   -- v0.10.88: a gift attached (bright and pulsing until claimed)
   local gw=0
   if type(it.gift)=='table' then
    gw=ps+2;local open=Mail.HasGift(it);local pa=open and (PDA.Animated() and (.75+.25*math.sin(now()*4)) or 1) or .45
    glyph(ui,(it.gift[1] and it.gift[1].v) and 'Voucher' or 'Parcel',pr.x-gw,pr.y+2,ps-4,open and gold or P.muted,pa)
   end
   hit(ui,pr,function() Mail.Pin(it,st.folder=='sent' and 'sent' or 'inbox',not it.pin) end,'pin:'..tostring(it.id))
   line(ui,Mail.Subject(it),tx,r.y+10+lh(),tw-ps-8-gw,it.fx=='glitch' and red or unread and P.accent or P.text)
   hit(ui,r,function() C.Open(it) end,'mail:'..tostring(it.id))
  end
  y=y+rh
 end
end
local function header(ui,pane,label,value,y)
 local lw=math.min(90,pane.w*.25)
 line(ui,label,pane.x+16,y,lw,P.muted);line(ui,value,pane.x+20+lw,y,pane.w-lw-40,P.text);return y+lh()+6
end
local function buttons(ui,pane,list,mx,my)
 local bh=math.max(28,lh()+12);local y=pane.y+pane.h-bh-12;local n=#list
 local bw=math.floor((pane.w-32-(n-1)*8)/math.max(1,n))
 for i,b in ipairs(list) do
  local r={x=pane.x+16+(i-1)*(bw+8),y=y,w=bw,h=bh}
  key(ui,r,b[1],false,inside(mx,my,r),b.c,b.off)
  if not b.off then hit(ui,r,b[2],b.id) end
 end
 return y
end
local function drawRead(ui,pane,mx,my)
 local m=selected();if not m then st.mode='none';return end
 local y=pane.y+14
 y=header(ui,pane,T('MailFrom','From'),Mail.From(m)..(m.ext and '  -  '..T('MailExternalLong','EXTERNAL MAIL, NOT VERIFIED') or ''),y)
 y=header(ui,pane,T('MailTo','To'),tostring(m.tn or m.to or ''),y)
 y=header(ui,pane,T('MailDate','Date'),Mail.When(m),y)
 ui:drawRect(pane.x+16,y+2,pane.w-32,1,.5,P.edge[1],P.edge[2],P.edge[3]);y=y+10
 line(ui,Mail.Subject(m),pane.x+16,y,pane.w-32,P.accent,UIFont.Medium);y=y+lh(UIFont.Medium)+10
 local bh=math.max(28,lh()+12);local bottom=pane.y+pane.h-bh-24
 -- v0.10.88: the attached gift, over the keys: what it holds, CLAIM (once) or CLAIMED.
 if type(m.gift)=='table' then
  local glines=Mail.GiftLines(m.gift);local rows=math.min(#glines,4);local ih=math.floor(lh()+10)
  local gh=lh()+18+rows*(ih+2)+(#glines>4 and lh()+4 or 0)
  local gb={x=pane.x+16,y=bottom-gh,w=pane.w-32,h=gh};bottom=gb.y-8
  local open=Mail.HasGift(m) and st.folder~='sent'
  local edge=open and gold or P.edge
  if open and PDA.Animated() then local g=.5+.5*math.sin(now()*3);for k=3,1,-1 do ui:drawRectBorder(gb.x-k,gb.y-k,gb.w+2*k,gb.h+2*k,(.08+.18*g)*(4-k)/3,gold[1],gold[2],gold[3]) end end
  PDA.Panel(ui,gb.x,gb.y,gb.w,gb.h,edge)
  glyph(ui,'Parcel',gb.x+10,gb.y+6,lh()+4,open and gold or P.muted)
  local pay=Mail.IsPay and Mail.IsPay(m)   -- 1.0.12 (user): a job's pay is not a gift
  local head=st.folder=='sent' and T('MailGiftSent','GIFT SENT') or m.claimed and T('MailClaimed','CLAIMED') or pay and T('MailPayBox','ATTACHED REWARD') or T('MailGiftBox','ATTACHED GIFT')
  line(ui,head,gb.x+18+lh(),gb.y+8,gb.w*.6,open and gold or P.muted)
  if open then line(ui,pay and T('MailPayOnce','The reward can be claimed only once.') or T('MailGiftOnce','Each gift can be claimed only once.'),gb.x+gb.w*.45,gb.y+8,gb.w*.55-12,P.muted,nil,.8) end
  local yy=gb.y+lh()+14;local TCl=PRPGE_TradersClient
  for i=1,rows do
   local gl=glines[i];local icon=gl.t and TCl and TCl.ItemIcon and TCl.ItemIcon(gl.t)
   if gl.voucher then glyph(ui,'Voucher',gb.x+14,yy,ih,gold) elseif icon then TCl.DrawIcon(ui,icon,gb.x+14,yy,ih) end
   line(ui,gl.text,gb.x+22+ih,yy+(ih-lh())/2,gb.w-40-ih,gl.voucher and gold or P.text);yy=yy+ih+2
  end
  if #glines>4 then line(ui,'+'..tostring(#glines-4),gb.x+22+ih,yy,gb.w-40,P.muted) end
 end
 -- v0.10.104 (WIP): a survivor mission mail: the three answers and the time left, or what happened to it.
 if m.sys=='Story' and st.folder~='sent' then bottom=C.StoryBlock(ui,pane,m,bottom,mx,my) end
 -- v0.10.58: long mails scroll (mouse wheel over the text); back to the top for each mail.
 local lines=wrapLines(Mail.Body(m),pane.w-48);local H=home()
 if st.bodyFor~=m.id then st.bodyFor=m.id;if ui._listScroll then ui._listScroll.mail_body=0 end end
 local shown=H and H.ListView and H.ListView(ui,'mail_body',lines,{x=pane.x+10,y=y,w=pane.w-20,h=bottom-y},y,lh()+3,bottom) or lines
 local bc=m.fx=='glitch' and {.95,.55,.50} or P.text
 for _,ln in ipairs(shown) do
  if y+lh()>bottom then break end
  line(ui,ln,pane.x+18,y,pane.w-44,bc);y=y+lh()+3
 end
 if m.sys=='Story' and st.note and st.note.id==m.id then C.DrawNote(ui,pane,st.note,y+10) end   -- v0.10.105
 local list={}
 if st.folder~='sent' and not m.sys and m.f and m.f~='' then
  -- Replies only to contacts (the book is mutual).
  list[#list+1]={T('MailReply','REPLY'),function() C.Reply(m) end,id='reply'}
  local blocked=Mail.IsBlocked(m.f)
  list[#list+1]={blocked and T('MailUnblock','UNBLOCK') or T('MailBlock','BLOCK'),function() Mail.Block(m.f,not blocked) end,c=blocked and P.accent or amber,id='block'}
 end
 if Mail.HasGift(m) and st.folder~='sent' then list[#list+1]={T('MailClaim','CLAIM'),function() Mail.Claim(m) end,c=gold,id='claim'} end   -- v0.10.88
 if st.folder~='sent' and m.sys=='PawnMarket' then local MK=PRPGE_PDAMarket;if MK and MK.MailKeys then pcall(MK.MailKeys,m,list) end end   -- 1.0.12: a counter offer: ACCEPT / REFUSE
 -- v0.10.97: no pin key in the open mail - the pin icon on its row in the list pins / unpins it.
 -- v0.10.54: deleting asks first.
 -- v0.10.105: the mails of a survivor mission in progress cannot be deleted
 local locked=Mail.Locked(m)
 if locked then local s=T('MisLockedTag','Can be deleted once the mission is over.');local bh2=math.max(28,lh()+12);line(ui,s,pane.x+pane.w/2-math.min(width(s),pane.w-40)/2,pane.y+pane.h-bh2-12+(bh2-lh())/2,pane.w-40,P.muted,nil,.85) end
 if not locked then list[#list+1]={T('MailDelete','DELETE'),function() C.Confirm(Mail.HasGift(m) and st.folder~='sent' and T('MailDeleteGiftQ','This mail has a gift you have not claimed. Delete it anyway? The gift will be lost.') or T('MailDeleteConfirm','Are you sure you want to delete this mail?'),T('MailDelete','DELETE'),function() Mail.Delete(m,st.folder=='sent' and 'sent' or 'inbox');st.mode='none';st.sel=nil end) end,c=red,id='delete'} end
 buttons(ui,pane,list,mx,my)
end
-- v0.10.104 (WIP): survivor missions.
local function minutes(n) return Mail.LeftText(n) end   -- v0.10.107: hours when long
local function answerIn(n) return (T('MisAnswerIn','Answer within [T]'):gsub('%[T%]',minutes(n))) end
-- the three answers look alike and come in a mixed order (fixed per mail): nothing gives away what will happen
local PERM={{1,2,3},{2,3,1},{3,1,2},{1,3,2},{2,1,3},{3,2,1}}
function C.AnswerOrder(m) local n=math.floor(tonumber(m and m.id) or 0);return PERM[(n*5+3)%6+1] end
function C.MissionStatus(x)
 if x.state=='done' then return T('MisDone','COMPLETED'),P.phosphor end
 if x.state=='failed' then return T('MisLost','FAILED'),red end
 local left=Mail.MinutesLeft(x);if left then return answerIn(left),Mail.StoryCritical(x.st,x.step) and red or sky end   -- v0.10.107
 return C.WaitText(x),sky
end
-- 1.0.11: how long until their reply (a reply waits for its story time - up to an in-game day - and read as stuck)
function C.WaitText(x)
 local at=x and tonumber(x.wat);local nowH=Mail.GameHours and Mail.GameHours()
 if at and nowH and at>nowH then return (T('MisWaitIn','Waiting for their reply - about [T]'):gsub('%[T%]',minutes(math.max(1,math.floor((at-nowH)*60+.5))))) end
 return T('MisWaiting','Waiting for their reply...')
end
local function needText(need)
 local Mc=PRPGE_Mail;if Mc and Mc.ItemText then return Mc.ItemText(need) end   -- v0.10.110: "$60" for money
 local TCl=PRPGE_TradersClient;local out={}
 for _,g in ipairs(need or {}) do out[#out+1]=(TCl and TCl.ItemName and TCl.ItemName(g.t) or tostring(g.t))..' x'..tostring(g.n) end
 return table.concat(out,', ')
end
function C.StoryBlock(ui,pane,m,bottom,mx,my)
 local x=Mail.Mission(m.mid);local def=Mail.StoryStep(m.st,m.step)
 local kh=math.max(28,lh()+12)
 if x and x.state=='active' and x.step==m.step and not x.waiting and def and def.opts then
  local pend=Mail.storyPending and Mail.storyPending.mid==m.mid and now()-Mail.storyPending.at<6
  local order=def.deliver and {1,2} or C.AnswerOrder(m)   -- v0.10.106: a delivery: send it / do not, in that order
  local bh=lh()*2+26+#order*(kh+6)
  local box={x=pane.x+16,y=bottom-bh,w=pane.w-32,h=bh}
  local left=Mail.MinutesLeft(x) or 0;local pulse=PDA.Animated() and (.65+.35*math.sin(now()*5)) or 1
  local bc=Mail.StoryCritical(m.st,m.step) and red or sky
  if PDA.Animated() then for k=3,1,-1 do ui:drawRectBorder(box.x-k,box.y-k,box.w+2*k,box.h+2*k,(.10+.15*pulse)*(4-k)/3,bc[1],bc[2],bc[3]) end end
  PDA.Panel(ui,box.x,box.y,box.w,box.h,bc)
  local fim=Mail.FactionInfo and Mail.FactionInfo(x)   -- 1.0.5: an A-Life faction's mission
  local tag=(fim and fim.tag or T('MisTag','SURVIVOR MISSION'))..(Mail.StoryCritical(m.st,m.step) and ('  //  '..T('MisCritical','CRITICAL')) or '')
  glyph(ui,'Danger',box.x+10,box.y+6,lh()+4,bc,pulse)
  line(ui,tag,box.x+20+lh(),box.y+8,box.w*.55-lh(),bc)
  local s=answerIn(left);line(ui,s,box.x+box.w-12-math.min(width(s),box.w*.4),box.y+8,box.w*.4,bc,nil,pulse)
  line(ui,T('MisChoose','Choose your answer:'),box.x+12,box.y+14+lh(),box.w-24,P.muted)
  for i,c in ipairs(order) do
   local r={x=box.x+12,y=box.y+lh()*2+20+(i-1)*(kh+6),w=box.w-24,h=kh}
   local label=Mail.StoryText(m.st,m.step,'O'..c)
   local need=def.need and def.need[c]
   if need and def.deliver then
    local have=Mail.HaveItems(need)
    label='     '..label..'  ('..needText(need)..')'..(have and '' or '  -  '..T('MisNoItem',"You don't carry it"))
    key(ui,r,label,false,have and inside(mx,my,r),P.accent,pend or not have)
    local TCl=PRPGE_TradersClient;local tex=TCl and TCl.ItemIcon and TCl.ItemIcon(need[1].t);if tex then TCl.DrawIcon(ui,tex,r.x+8,r.y+3,kh-6,have and 1 or .45) end
    if not pend and have then hit(ui,r,function() C.Deliver(m) end,'story:'..c) end
   else
    if need then label=label..'  ('..T('MisNeeds','Sends')..': '..needText(need)..')' end
    key(ui,r,label,false,inside(mx,my,r),P.accent,pend)
    if not pend then hit(ui,r,function() Mail.StoryAnswer(m,c) end,'story:'..c) end
   end
  end
  return box.y-8
 end
 -- v0.10.105: what happened to this mail, in a box right under its text (drawn after the body, C.DrawNote)
 local head,s,c,tc
 if m.ans then head=T('MisYourAnswer','YOUR ANSWER');s=Mail.StoryText(m.st,m.step,'R'..tostring(m.ans));c=P.accent;tc=P.text
  if def and def.deliver and tonumber(m.ans)==1 and def.need and def.need[1] then s=s..'\n\n'..(T('MisSentItem','Sent: [ITEM]'):gsub('%[ITEM%]',needText(def.need[1]))) end   -- v0.10.106
  if x and x.state=='active' and x.step==m.step and x.waiting then s=s..'\n\n'..C.WaitText(x) end
 elseif x and x.state=='active' and x.step==m.step and x.waiting then head=T('MisTag','SURVIVOR MISSION');s=C.WaitText(x);c=sky;tc=sky
 elseif def and def.opts then head=T('MisTag','SURVIVOR MISSION');s=T('MisExpired','No answer was sent in time.');c=red;tc=red end
 st.note=nil
 if not s then return bottom end
 local ls=wrapLines(s,pane.w-60);local h=lh()+16+#ls*(lh()+3)+8
 st.note={id=m.id,head=head,ls=ls,c=c,tc=tc,h=h}
 return bottom-h-10
end
function C.DrawNote(ui,pane,n,y)
 local box={x=pane.x+16,y=y,w=pane.w-32,h=n.h}
 PDA.Panel(ui,box.x,box.y,box.w,box.h,n.c)
 line(ui,n.head,box.x+12,box.y+8,box.w-24,n.c)
 local yy=box.y+lh()+14
 for _,ln in ipairs(n.ls) do line(ui,ln,box.x+14,yy,box.w-28,n.tc);yy=yy+lh()+3 end
end
local function drawMissionList(ui,area,y,bottom,mx,my)
 local H=home();local items=Mail.Missions(st.mtab or 'active')
 local rh=math.floor(lh()*2+16)
 if #items==0 then
  local yy=y+10;for _,ln in ipairs(wrapLines(T('MisNone','No missions here.'),area.w-30)) do line(ui,ln,area.x+14,yy,area.w-28,P.muted);yy=yy+lh()+3 end
  if (st.mtab or 'active')=='active' then yy=yy+6;for _,ln in ipairs(wrapLines(T('MisHint','Survivor missions arrive by mail.'),area.w-30)) do line(ui,ln,area.x+14,yy,area.w-28,P.muted,nil,.85);yy=yy+lh()+3 end end
  return
 end
 local shown=H and H.ListView and H.ListView(ui,'mail_missions_'..tostring(st.mtab),items,area,y,rh,bottom) or items
 for _,x in ipairs(shown) do
  if y+rh>bottom+1 then break end
  local r={x=area.x+10,y=y,w=area.w-24,h=rh-4};local sel=st.mode=='mission' and st.mission==x.mid
  local s,c=C.MissionStatus(x)
  ui:drawRect(r.x,r.y,r.w,r.h,sel and .9 or inside(mx,my,r) and .7 or .45,(sel and P.buttonHover or P.row)[1],(sel and P.buttonHover or P.row)[2],(sel and P.buttonHover or P.row)[3])
  ui:drawRect(r.x,r.y,3,r.h,1,c[1],c[2],c[3])
  glyph(ui,'Contract',r.x+6,r.y+6,16,c,.9)
  line(ui,Mail.StoryTitle(x.st),r.x+26,r.y+6,r.w-34,P.text)
  line(ui,s,r.x+26,r.y+10+lh(),r.w-34,c)
  hit(ui,r,function() st.mode='mission';st.mission=x.mid end,'mission:'..tostring(x.mid))
  y=y+rh
 end
end
C.DrawMissionList=drawMissionList
local function mailById(id) for _,m in ipairs(Mail.inbox) do if m.id==id then return m end end end
function C.OpenMission(x)
 local m=x and mailById(x.mail);if not m then return false end
 st.folder='inbox';C.Open(m);return true
end
-- v0.10.106: send the item a survivor asks for (asks first; the package leaves once the server took it)
function C.Deliver(m)
 local def=Mail.StoryStep(m.st,m.step);local need=def and def.need and def.need[1];if not need then return false end
 local who=Mail.StoryFrom(m.st)
 C.Confirm((T('MisSendQ','Send [ITEM] to [NAME]?'):gsub('%[ITEM%]',needText(need)):gsub('%[NAME%]',who)),T('MisSend','SEND'),
  function() Mail.StoryAnswer(m,1,Mail.TradeInfo(need,who)) end)
 return true
end
-- v0.10.106: one mission (status, outcome, conversation, OPEN MAIL), for Operations; open = what OPEN MAIL does
function C.MissionPane(ui,pane,mx,my,x,open)
 local y=pane.y+14
 line(ui,Mail.StoryTitle(x.st),pane.x+16,y,pane.w-32,P.accent,UIFont.Medium);y=y+lh(UIFont.Medium)+4
 local fi=Mail.FactionInfo and Mail.FactionInfo(x)   -- 1.0.5: an A-Life faction's mission
 local tag=(fi and fi.tag or T('MisTag','SURVIVOR MISSION'))..(Mail.StoryCritical(x.st,x.step) and ('  //  '..T('MisCritical','CRITICAL')) or '')
 line(ui,tag,pane.x+16,y,pane.w-32,Mail.StoryCritical(x.st,x.step) and red or P.muted,nil,.9);y=y+lh()+8
 y=header(ui,pane,T('MailFrom','From'),Mail.StoryFrom(x.st),y)
 if fi then y=header(ui,pane,T('ALFaction','Faction'),fi.group,y);if fi.rel then y=header(ui,pane,T('ALStanding','Standing'),fi.rel,y) end end
 local s,c=C.MissionStatus(x);local lw=math.min(90,pane.w*.25)
 line(ui,T('MisStatus','Status'),pane.x+16,y,lw,P.muted);line(ui,s,pane.x+20+lw,y,pane.w-lw-40,c);y=y+lh()+6
 y=header(ui,pane,T('MisStarted','Started'),Mail.When({h=x.h0}),y)
 if x.h1 then y=header(ui,pane,T('MisEnded','Ended'),Mail.When({h=x.h1}),y) end
 local rows={}
 if x.ending then
  rows[#rows+1]={T('MisOutcome','Outcome')..':',P.muted}
  for _,ln in ipairs(wrapLines(Mail.StoryText(x.st,x.ending,'End'),pane.w-48)) do rows[#rows+1]={ln,c} end
  if fi then for _,o in ipairs(fi.out) do for _,ln in ipairs(wrapLines(o[1],pane.w-48)) do rows[#rows+1]={ln,o[2] and P.phosphor or red} end end end   -- 1.0.5: what the answer did
  rows[#rows+1]={'',P.muted}
 end
 rows[#rows+1]={T('MisLog','CONVERSATION'),P.accent}
 local full=x.state~='active'
 for _,e in ipairs(x.log or {}) do
  if not e.silent then
   for _,ln in ipairs(wrapLines(Mail.StoryFrom(x.st)..': '..Mail.StoryText(x.st,e.step,'S'),pane.w-48)) do rows[#rows+1]={ln,full and P.accent or P.text} end
   if full then for _,ln in ipairs(wrapLines(Mail.StoryText(x.st,e.step,'B'),pane.w-64)) do rows[#rows+1]={'    '..ln,P.text} end end
  end
  if e.c then
   local you=Mail.StoryText(x.st,e.step,(full and 'R' or 'O')..tostring(e.c))
   if full then rows[#rows+1]={'',P.text} end
   for _,ln in ipairs(wrapLines(T('MisYou','You')..': '..you,pane.w-64)) do rows[#rows+1]={'    '..ln,full and sky or P.text} end
  elseif e.late then rows[#rows+1]={'    '..T('MisExpired','No answer was sent in time.'),red} end
  if full then rows[#rows+1]={'',P.text} end
 end
 ui:drawRect(pane.x+16,y+2,pane.w-32,1,.5,P.edge[1],P.edge[2],P.edge[3]);y=y+10
 local bh=math.max(28,lh()+12);local bottom=pane.y+pane.h-bh-24;local H=home()
 local shown=H and H.ListView and H.ListView(ui,'mission_log',rows,{x=pane.x+10,y=y,w=pane.w-20,h=bottom-y},y,lh()+3,bottom) or rows
 for _,rw in ipairs(shown) do if y+lh()>bottom then break end;line(ui,rw[1],pane.x+18,y,pane.w-44,rw[2]);y=y+lh()+3 end
 local list={}
 if mailById(x.mail) then list[#list+1]={T('MisOpenMail','OPEN MAIL'),function() (open or C.OpenMission)(x) end,id='openmail'} end
 if #list>0 then buttons(ui,pane,list,mx,my) end
end
local function drawMission(ui,pane,mx,my) local x=Mail.Mission(st.mission);if not x then st.mode='none';return end;C.MissionPane(ui,pane,mx,my,x) end
local function seenText(c)
 if c.on or not c.seen then return nil end
 return T('ContactSeen','Last seen')..': '..Mail.When({h=c.seen})
end
local function drawContact(ui,pane,mx,my)
 local u=st.contact;local found=Mail.Contact(u)
 if not found then st.mode='none';return end
 local bh=math.max(28,lh()+12)
 local fh=math.floor(math.min(pane.h*.55,pane.h-bh-lh(UIFont.Large)-lh()*3-60));local fw=math.floor(fh*.62)
 local cx=pane.x+pane.w/2;local fy=pane.y+18
 local face={x=math.floor(cx-fw/2),y=fy,w=fw,h=fh}
 ui:drawRect(face.x,face.y,face.w,face.h,1,P.well[1],P.well[2],P.well[3])
 local ec=found.on and P.phosphor or red
 ui:drawRectBorder(face.x,face.y,face.w,face.h,.7,ec[1],ec[2],ec[3])
 local shown=Faces.Place('big',ui,face.x+1,face.y+1,face.w-2,face.h-2,found,offlineText())
 if not shown then glyph(ui,'Profession',cx-36,fy+fh/2-36,72,found.on and P.phosphor or red,.8) end
 local y=fy+fh+12
 local n=tostring(found.n or u);local sc=line(ui,n,cx-math.min(width(n,UIFont.Large),pane.w-40)/2,y,pane.w-40,P.text,UIFont.Large)
 y=y+lh(UIFont.Large)*sc+6
 local s=(found.on and T('MailOnline','ONLINE') or offlineText())..'  //  '..tostring(u)
 line(ui,s,cx-math.min(width(s),pane.w-40)/2,y,pane.w-40,found.on and P.phosphor or red);y=y+lh()+4
 local seen=seenText(found)
 if seen then line(ui,seen,cx-math.min(width(seen),pane.w-40)/2,y,pane.w-40,P.muted);y=y+lh()+4 end
 local blocked=Mail.IsBlocked(u)
 if blocked then local b=T('MailBlockedInfo','You do not receive mail from this survivor.');line(ui,b,cx-math.min(width(b),pane.w-40)/2,y,pane.w-40,red) end
 buttons(ui,pane,C.WithTrade(u,found,blocked,{
  {T('MailWrite','WRITE'),function() C.Compose(u,'','') end,off=blocked,id='write'},
  {blocked and T('MailUnblock','UNBLOCK') or T('MailBlock','BLOCK'),function() Mail.Block(u,not blocked) end,c=blocked and P.accent or amber,id='block'},
  {T('ContactRemove','REMOVE'),function() C.Confirm(T('ContactRemoveConfirm','Remove this survivor from your contacts? You will be removed from theirs too.'),T('ContactRemove','REMOVE'),function() Mail.RemoveContact(u);st.mode='none';st.contact=nil end) end,c=red,id='remove'},
 }),mx,my)
end
-- 1.0.12 (user): TRADE with an online contact (the request pops up on their PDA)
function C.WithTrade(u,found,blocked,keys)
 local Q=PRPGE_PlayerTrade;if not (Q and Q.Enabled and Q.Enabled()) then return keys end
 local wait=Q.Pending(u)
 table.insert(keys,2,{wait and T('TrdWaitKey','WAITING...') or T('TrdTradeKey','TRADE'),function() Q.Invite(u) end,c=gold,off=blocked or not found.on or wait,id='trade'})
 return keys
end
-- Add a contact: who is standing near you right now (the server decides).
local function drawAdd(ui,pane,mx,my)
 Mail.Scan(false)
 local t=now();local cx=pane.x+pane.w/2;local y=pane.y+14
 line(ui,T('ContactAddTitle','ADD A CONTACT'),pane.x+16,y,pane.w-32,P.accent,UIFont.Medium);y=y+lh(UIFont.Medium)+4
 for _,ln in ipairs(wrapLines(T('ContactAddInfo','Survivors standing near you. They get your request on their PDA and must accept it.'),pane.w-32)) do
  line(ui,ln,pane.x+16,y,pane.w-32,P.muted);y=y+lh()+2
 end
 -- Radar sweep.
 local ry=y+46;local ring=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_PDA_Ring.png')
 if ring then
  for i=0,2 do
   local k=PDA.Animated() and ((t*.6+i/3)%1) or (i+1)/4;local rr=10+34*k
   ui:drawTextureScaled(ring,cx-rr,ry-rr,rr*2,rr*2,.5*(1-k),P.phosphor[1],P.phosphor[2],P.phosphor[3])
  end
 end
 glyph(ui,'Radar',cx-14,ry-14,28,P.accent)
 y=ry+48
 local list=Mail.nearby or {}
 if Mail.Single() then
  for _,ln in ipairs(wrapLines(T('ContactSingle','Single player: contacts are added face to face in multiplayer.'),pane.w-40)) do line(ui,ln,cx-math.min(width(ln),pane.w-40)/2,y,pane.w-40,P.muted);y=y+lh()+3 end
 elseif #list==0 then
  local s=(t-(Mail.scanAt or -100)<1.2 and not Mail.nearbyAt) and T('ContactScanning','Scanning...') or T('ContactNobody','Nobody near you. Get closer to another survivor.')
  for _,ln in ipairs(wrapLines(s,pane.w-40)) do line(ui,ln,cx-math.min(width(ln),pane.w-40)/2,y,pane.w-40,P.muted);y=y+lh()+3 end
 else
  local rh=math.max(60,lh()*2+26);local bottom=pane.y+pane.h-math.max(28,lh()+12)-20
  for i,n in ipairs(list) do
   if y+rh>bottom then break end
   local r={x=pane.x+16,y=y,w=pane.w-32,h=rh-6}
   ui:drawRect(r.x,r.y,r.w,r.h,.55,P.row[1],P.row[2],P.row[3])
   local face={x=r.x+6,y=r.y+4,w=math.floor((r.h-8)*.78),h=r.h-8}
   ui:drawRect(face.x,face.y,face.w,face.h,1,P.well[1],P.well[2],P.well[3])
   if not Faces.Place('near:'..tostring(n.u),ui,face.x+1,face.y+1,face.w-2,face.h-2,{u=n.u,look=n.look,on=true}) then glyph(ui,'Profession',face.x+4,face.y+6,face.w-8,P.muted,.7) end
   local tx=face.x+face.w+10;local kw=math.min(190,math.floor(r.w*.38))
   line(ui,n.n or n.u,tx,r.y+8,r.x+r.w-kw-tx-16,P.text)
   line(ui,string.format('%.1f m',tonumber(n.dist) or 0),tx,r.y+12+lh(),120,P.muted,nil,.85)
   local kr={x=r.x+r.w-kw-8,y=r.y+(r.h-(lh()+12))/2,w=kw,h=lh()+12}
   if n.sent then key(ui,kr,T('ContactRequested','REQUEST SENT'),false,false,P.muted,true)
   else key(ui,kr,T('ContactSendRequest','SEND REQUEST'),false,inside(mx,my,kr),amber);hit(ui,kr,function() Mail.RequestContact(n.u) end,'request:'..tostring(n.u)) end
   y=y+rh
  end
 end
 buttons(ui,pane,{{T('ContactScan','SCAN AGAIN'),function() Mail.Scan(true) end,id='scan'},{T('MailCancel','CANCEL'),function() st.mode='none' end,c=P.muted,id='cancel'}},mx,my)
end
local function drawCompose(ui,pane,mx,my)
 local c=st.compose or {};local y=pane.y+14;local lw=math.min(90,pane.w*.25)
 local admin=isAdmin() and not Mail.Single()
 if c.announce and not admin then c.announce=false end
 -- Recipient (v0.10.54), two ways: pick a contact from the AGENDA (verified), or
 -- write the exact character name of anyone else (external mail, not verified).
 line(ui,T('MailTo','To'),pane.x+16,y+5,lw,P.muted)
 local kw=110;local extra=kw+8+(admin and 130 or 0)
 local toR={x=pane.x+20+lw,y=y,w=pane.w-lw-36-extra,h=math.max(24,lh()+10)}
 local to=c.to and c.to~='' and Mail.Contact(c.to)
 if c.to and c.to~='' and not to then c.to=nil end
 if c.announce or to then
  local tf=C.fields.to;if tf and tf:isVisible() then tf:setVisible(false) end
  Skin.Rounded(ui,toR.x,toR.y,toR.w,toR.h,4,P.well,1);ui:drawRectBorder(toR.x,toR.y,toR.w,toR.h,.6,P.phosphor[1],P.phosphor[2],P.phosphor[3])
  if c.announce then line(ui,T('MailEveryone','EVERY SURVIVOR'),toR.x+8,toR.y+(toR.h-lh())/2,toR.w-16,P.text)
  else
   local tag=T('MailVerified','CONTACT');local tw=width(tag)+16
   line(ui,Mail.NameOf(c.to),toR.x+8,toR.y+(toR.h-lh())/2,toR.w-tw-40,P.text)
   Skin.Rounded(ui,toR.x+toR.w-tw-30,toR.y+3,tw,toR.h-6,4,P.buttonHover,1)
   line(ui,tag,toR.x+toR.w-tw-22,toR.y+(toR.h-lh())/2,tw-8,P.phosphor,nil,.85)
   local xr={x=toR.x+toR.w-24,y=toR.y+2,w=22,h=toR.h-4}
   key(ui,xr,'x',false,inside(mx,my,xr),red);hit(ui,xr,function() c.to=nil;c.pick=false end,'clear_to')
  end
 elseif not c.pick then
  place(field('to',false,40),ui,toR)
 end
 local ar={x=toR.x+toR.w+8,y=y,w=kw,h=toR.h}
 key(ui,ar,T('MailAgenda','AGENDA'),c.pick==true,inside(mx,my,ar))
 hit(ui,ar,function() c.pick=not c.pick;c.announce=false end,'agenda')
 if admin then
  local alr={x=ar.x+ar.w+8,y=y,w=122,h=toR.h}
  key(ui,alr,T('MailAnnounce','ALL'),c.announce==true,inside(mx,my,alr),amber)
  hit(ui,alr,function() c.announce=not c.announce;c.pick=false end,'announce')
 end
 y=y+toR.h+4
 local typed=not c.announce and not to and text(C.fields.to):gsub('%s','')~=''
 if to and not to.on and not c.announce then line(ui,T('MailOfflineNote','Offline: they will read it when they come back.'),toR.x,y,toR.w,amber,nil,.85)
 elseif typed then line(ui,T('MailExternalNote','External mail: the exact character name; it arrives as not verified.'),toR.x,y,pane.w-lw-36,amber,nil,.85)
 elseif not c.announce and not to then line(ui,T('MailToHint','Write the exact character name, or pick a contact in AGENDA.'),toR.x,y,pane.w-lw-36,P.muted,nil,.85) end
 y=y+lh()+6
 -- AGENDA list: covers the form (the text boxes are top-level, so they hide meanwhile).
 if c.pick then
  for _,id in ipairs({'subject','body','to'}) do local e=C.fields[id];if e and e:isVisible() then e:setVisible(false) end end
  local box={x=toR.x,y=y,w=pane.x+pane.w-16-toR.x,h=pane.y+pane.h-y-16}
  PDA.Panel(ui,box.x,box.y,box.w,box.h,P.accent)
  local rh=math.max(30,lh()+16);local yy=box.y+8
  if #Mail.contacts==0 then line(ui,T('ContactNone','No contacts yet. Stand near a survivor and use + ADD CONTACT.'),box.x+12,yy+4,box.w-24,P.muted) end
  for _,ct in ipairs(Mail.contacts) do
   if yy+rh>box.y+box.h-6 then break end
   local r={x=box.x+8,y=yy,w=box.w-16,h=rh-4}
   local hov=inside(mx,my,r)
   ui:drawRect(r.x,r.y,r.w,r.h,hov and .8 or .45,P.row[1],P.row[2],P.row[3])
   Skin.Rounded(ui,r.x+8,r.y+r.h/2-4,8,8,4,ct.on and P.phosphor or red,1)
   line(ui,ct.n or ct.u,r.x+24,r.y+(r.h-lh())/2,r.w*.6,P.text)
   local s=ct.on and T('MailOnline','ONLINE') or offlineText()
   line(ui,s,r.x+r.w-width(s)-10,r.y+(r.h-lh())/2,r.w*.35,ct.on and P.phosphor or red,nil,.85)
   hit(ui,r,function() c.to=ct.u;c.pick=false;setText(C.fields.to,'') end,'pick:'..tostring(ct.u))
   yy=yy+rh
  end
  return
 end
 line(ui,T('MailSubject','Subject'),pane.x+16,y+5,lw,P.muted)
 local sr={x=pane.x+20+lw,y=y,w=pane.w-lw-36,h=math.max(24,lh()+10)}
 place(field('subject',false,60),ui,sr);y=y+sr.h+10
 local bh=math.max(28,lh()+12)
 local br={x=pane.x+16,y=y,w=pane.w-32,h=math.max(60,pane.y+pane.h-bh-30-y)}
 place(field('body',true,600),ui,br)
 local used=#text(C.fields.body);local cnt=tostring(used)..' / 600'
 line(ui,cnt,br.x+br.w-width(cnt),br.y+br.h+2,120,used>560 and amber or P.muted,nil,.8)
 buttons(ui,pane,{
  {T('MailSend','SEND'),function() C.SendNow() end,id='send'},
  {T('MailCancel','CANCEL'),function() st.mode='none';st.compose=nil;C.Hide() end,c=P.muted,id='cancel'},
 },mx,my)
end
-- The envelope animation (like the Mystery Box scene): it flies off along a
-- dotted trail while the uplink bar fills, then a check or a cross with the result.
local env
local function envelope(ui,x,y,w,a,c)
 if env==nil then env=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_Mail_Envelope.png') or false end
 local h=w*.66
 if env then ui:drawTextureScaled(env,x-w/2,y-h/2,w,h,a,c[1],c[2],c[3])
 else ui:drawRectBorder(x-w/2,y-h/2,w,h,a,c[1],c[2],c[3]) end
end
local function drawSending(ui,pane)
 local a=st.anim;local t=now();local el=t-a.t0
 local cx=pane.x+pane.w/2;local cy=pane.y+pane.h*.42
 local ring=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_PDA_Ring.png')
 if not a.result then
  -- Flight: from low left to the antenna on the right, looping while we wait.
  local k=(el/1.1)%1;local ease=k*k*(3-2*k)
  local x0,y0=cx-pane.w*.28,cy+pane.h*.12;local x1,y1=cx+pane.w*.28,cy-pane.h*.18
  for i=1,10 do
   local q=math.max(0,ease-i*.035);local tx=x0+(x1-x0)*q;local ty=y0+(y1-y0)*q-math.sin(q*math.pi)*40
   ui:drawRect(tx-2,ty-2,4,4,.5*(1-i/11),P.phosphor[1],P.phosphor[2],P.phosphor[3])
  end
  local ex=x0+(x1-x0)*ease;local ey=y0+(y1-y0)*ease-math.sin(ease*math.pi)*40
  envelope(ui,ex,ey,64*(1-.35*ease),1-.6*math.max(0,ease-.7)/.3,P.accent)
  -- Antenna with pulses.
  ui:drawRect(x1+20,y1-30,4,60,1,P.accent[1],P.accent[2],P.accent[3])
  if ring then for i=0,1 do local q=t*1.2+i/2;q=q-math.floor(q);local rr=8+40*q;ui:drawTextureScaled(ring,x1+22-rr,y1-30-rr,rr*2,rr*2,.5*(1-q),P.phosphor[1],P.phosphor[2],P.phosphor[3]) end end
  local dots=math.floor(t*3);dots=dots-math.floor(dots/4)*4   -- 1.0.9: never % on the game clock (wrong past 2^31 in the game's Lua)
  local label=T('MailSendingTitle','SENDING MAIL')..string.rep('.',math.max(0,math.min(3,dots)))
  line(ui,label,cx-math.min(width(label,UIFont.Medium),pane.w-40)/2,cy+pane.h*.22,pane.w-40,P.accent,UIFont.Medium)
  local to=T('MailTo','To')..': '..tostring(a.to or '')
  line(ui,to,cx-math.min(width(to),pane.w-40)/2,cy+pane.h*.22+lh(UIFont.Medium)+6,pane.w-40,P.muted)
  local bw=pane.w*.5;local by=cy+pane.h*.22+lh(UIFont.Medium)+lh()+18
  ui:drawRect(cx-bw/2,by,bw,6,1,P.well[1],P.well[2],P.well[3])
  ui:drawRect(cx-bw/2,by,bw*math.min(1,el/C.SEND_MIN)*.92,6,1,P.phosphor[1],P.phosphor[2],P.phosphor[3])
 else
  local ok=a.result.ok;local c=ok and P.phosphor or red;local k=math.min(1,(t-a.result.at)/.3)
  if ring then local rr=30+50*k;ui:drawTextureScaled(ring,cx-rr,cy-rr,rr*2,rr*2,.8*(1-k*.6),c[1],c[2],c[3]) end
  Skin.Rounded(ui,cx-34,cy-34,68,68,34,P.well,1)
  ui:drawRectBorder(cx-34,cy-34,68,68,1,c[1],c[2],c[3])
  if ok then
   for i=0,11 do local q=i/11;ui:drawRect(cx-18+q*12-2,cy+q*12-2,4,4,1,c[1],c[2],c[3]) end
   for i=0,17 do local q=i/17;ui:drawRect(cx-6+q*26-2,cy+12-q*28-2,4,4,1,c[1],c[2],c[3]) end
  else
   for i=0,17 do local q=i/17;ui:drawRect(cx-16+q*32-2,cy-16+q*32-2,4,4,1,c[1],c[2],c[3]);ui:drawRect(cx+16-q*32-2,cy-16+q*32-2,4,4,1,c[1],c[2],c[3]) end
  end
  local title=ok and (a.op=='Announce' and T('MailRAnnounced','Announcement sent to every survivor.') or T('MailSentOk','MAIL SENT SUCCESSFULLY')) or T('MailSendFailed','MAIL NOT SENT')
  line(ui,title,cx-math.min(width(title,UIFont.Medium),pane.w-40)/2,cy+56,pane.w-40,c,UIFont.Medium)
  local sub=ok and (T('MailTo','To')..': '..tostring(a.to or '')) or T('MailR'..tostring(a.result.code),tostring(a.result.code))
  line(ui,sub,cx-math.min(width(sub),pane.w-40)/2,cy+60+lh(UIFont.Medium),pane.w-40,P.muted)
 end
end
local function drawEmpty(ui,pane)
 local cx=pane.x+pane.w/2;local cy=pane.y+pane.h*.38
 local ring=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_PDA_Ring.png');local t=now()
 if ring and PDA.Animated() then
  for i=0,1 do local k=(t*.4+i/2)%1;local rr=40+120*k;ui:drawTextureScaled(ring,cx-rr,cy-rr,rr*2,rr*2,.35*(1-k),P.phosphor[1],P.phosphor[2],P.phosphor[3]) end
 end
 glyph(ui,'Mail',cx-40,cy-40,80,P.accent,.95)
 local y=cy+56
 local n=Mail.Unread();local s=n>0 and tostring(n)..' '..T('MailUnreadWord','unread') or T('MailAllRead','No unread mail')
 line(ui,s,cx-math.min(width(s,UIFont.Medium),pane.w-40)/2,y,pane.w-40,n>0 and amber or P.text,UIFont.Medium);y=y+lh(UIFont.Medium)+10
 if #Mail.requests>0 then
  local rq=tostring(#Mail.requests)..' '..T('ContactRequestsWaiting','contact requests waiting')
  line(ui,rq,cx-math.min(width(rq),pane.w-40)/2,y,pane.w-40,amber);y=y+lh()+8
 end
 for _,ln in ipairs(wrapLines(T('MailHint','Open a mail on the left, or pick a survivor in CONTACTS to write to them.'),pane.w-60)) do
  line(ui,ln,cx-math.min(width(ln),pane.w-60)/2,y,pane.w-60,P.muted);y=y+lh()+3
 end
end
function C.Render(ui)
 ui._mailHits={};ui._lists={}
 -- Full sync once per opening of the page, then a light presence poll.
 if ui._mailOpen~=ui._pda then ui._mailOpen=ui._pda;Mail.Sync(true) else Mail.Presence(false) end
 animStep()
 local mx,my=getMouseX()-ui:getAbsoluteX(),getMouseY()-ui:getAbsoluteY()
 local r={x=14,y=76,w=ui.width-28,h=ui.height-90}
 PDA.Panel(ui,r.x,r.y,r.w,r.h,P.edge)
 -- 1.0.12 (user): a live trade with another survivor fills the page until it is closed
 local TV=PRPGE_PDAPlayerTrade;if TV and TV.Active() then C.Hide();st.confirm=nil;TV.Draw(ui,r,mx,my,function(rr,fn,id) hit(ui,rr,fn,id) end);return end
 local lw=math.min(380,math.floor(r.w*.36))
 local left={x=r.x+12,y=r.y+12,w=lw,h=r.h-24}
 PDA.Panel(ui,left.x,left.y,left.w,left.h,P.edge)
 -- Folder keys.
 local kh=math.max(28,lh()+12);local kw=math.floor((left.w-24-8)/3)
 local unread=Mail.Unread();local reqs=#Mail.requests
 local folders={{'inbox',T('MailInbox','INBOX')..(unread>0 and ' ('..unread..')' or '')},{'sent',T('MailSentFolder','SENT')},{'contacts',T('MailContacts','CONTACTS')..(reqs>0 and ' ('..reqs..')' or '')}}
 for i,f in ipairs(folders) do
  local kr={x=left.x+12+(i-1)*(kw+4),y=left.y+12,w=kw,h=kh}
  local hot=(f[1]=='inbox' and unread>0) or (f[1]=='contacts' and reqs>0)
  key(ui,kr,f[2],st.folder==f[1],inside(mx,my,kr),hot and amber or nil)
  hit(ui,kr,function() st.folder=f[1];if f[1]=='contacts' then Mail.Presence(true) end end,'folder:'..f[1])
 end
 local nr={x=left.x+12,y=left.y+18+kh,w=left.w-24,h=kh}
 -- v0.10.106: the survivor missions are tracked in OPERATIONS (no MISSIONS folder here any more)
 if st.folder=='missions' then st.folder='inbox' end
 if st.folder=='contacts' then
  key(ui,nr,T('ContactAdd_Key','+ ADD CONTACT'),st.mode=='add',inside(mx,my,nr),amber)
  hit(ui,nr,function() C.AddMode() end,'add')
 else
  key(ui,nr,T('MailNew_Key','+ NEW MAIL'),st.mode=='compose',inside(mx,my,nr))
  hit(ui,nr,function() C.Compose(st.mode=='contact' and st.contact or nil,'','') end,'new')
 end
 local listBottom=left.y+left.h-8
 -- v0.10.88: under the inbox / sent list: DELETE ALL (asks first; pinned mails stay) and MARK ALL READ.
 if st.folder~='contacts' and st.folder~='missions' and Mail.synced then
  local box=st.folder=='sent' and 'sent' or 'inbox';local by=left.y+left.h-12-kh
  local keys={}
  if box=='inbox' then keys[#keys+1]={T('MailReadAll','MARK ALL READ'),function() Mail.ReadAll() end,off=unread==0,id='readall'} end
  keys[#keys+1]={T('MailDeleteAll','DELETE ALL'),function()
   C.Confirm(box=='sent' and T('MailDeleteAllSentQ','Delete all sent mail? Pinned mails are kept.') or T('MailDeleteAllInboxQ','Delete all received mail? Pinned mails are kept.'),
    T('MailDeleteAll','DELETE ALL'),function() Mail.DeleteAll(box) end)
  end,c=red,off=Mail.Deletable(box)==0,id='deleteall'}
  local bw=math.floor((left.w-24-(#keys-1)*6)/#keys)
  for i,k in ipairs(keys) do
   local kr={x=left.x+12+(i-1)*(bw+6),y=by,w=bw,h=kh}
   key(ui,kr,k[1],false,inside(mx,my,kr),k.c,k.off);if not k.off then hit(ui,kr,k[2],k.id) end
  end
  listBottom=by-8
  -- 1.0.12 (Workshop request): every reward of the inbox at once
  local nr2=box=='inbox' and Mail.Rewards and Mail.Rewards() or 0
  if nr2>0 then
   local cr={x=left.x+12,y=by-kh-6,w=left.w-24,h=kh}
   key(ui,cr,T('MailClaimAll','COLLECT ALL REWARDS')..' ('..nr2..')',false,inside(mx,my,cr),gold)
   hit(ui,cr,function() Mail.ClaimAll() end,'claimall')
   listBottom=cr.y-8
  end
 end
 local listArea={x=left.x,y=nr.y+nr.h+8,w=left.w,h=listBottom-(nr.y+nr.h+8)}
 if not Mail.synced then line(ui,T('MailConnecting','Connecting to SURVIVOR.NET...'),left.x+14,listArea.y+8,left.w-28,P.muted)
 elseif st.folder=='missions' then drawMissionList(ui,listArea,listArea.y+4,listBottom,mx,my)   -- v0.10.104
 else drawList(ui,listArea,listArea.y+4,listBottom,mx,my) end
 -- Right pane.
 local pane={x=left.x+left.w+12,y=left.y,w=r.x+r.w-12-(left.x+left.w+12),h=left.h}
 PDA.Panel(ui,pane.x,pane.y,pane.w,pane.h,P.edge)
 if st.mode~='compose' or st.anim then C.Hide() end
 if st.anim then drawSending(ui,pane)
 elseif st.mode=='read' then drawRead(ui,pane,mx,my)
 elseif st.mode=='contact' then drawContact(ui,pane,mx,my)
 elseif st.mode=='add' then drawAdd(ui,pane,mx,my)
 elseif st.mode=='compose' then drawCompose(ui,pane,mx,my)
 elseif st.mode=='mission' then drawMission(ui,pane,mx,my)   -- v0.10.104
 end
 if st.mode=='none' and not st.anim then drawEmpty(ui,pane) end
 -- The confirmation covers the pane; only its two keys answer.
 local cf=st.confirm
 if cf and (cf.mode~=st.mode or cf.sel~=st.sel or cf.contact~=st.contact or st.anim) then st.confirm=nil;cf=nil end
 if cf then
  ui._mailHits={}
  ui:drawRect(pane.x+2,pane.y+2,pane.w-4,pane.h-4,.82,P.screen[1],P.screen[2],P.screen[3])
  local bw=math.min(pane.w-60,440);local bh2=lh()*4+math.max(28,lh()+12)+70
  local box={x=pane.x+(pane.w-bw)/2,y=pane.y+(pane.h-bh2)/2,w=bw,h=bh2}
  PDA.Panel(ui,box.x,box.y,box.w,box.h,red)
  glyph(ui,'Danger',box.x+16,box.y+16,28,red)
  local yy=box.y+18
  for _,ln in ipairs(wrapLines(cf.q,box.w-76)) do line(ui,ln,box.x+56,yy,box.w-72,P.text);yy=yy+lh()+4 end
  local kh2=math.max(28,lh()+12);local kw2=math.floor((box.w-40)/2);local ky=box.y+box.h-kh2-16
  local yr={x=box.x+16,y=ky,w=kw2,h=kh2};local nr2={x=box.x+24+kw2,y=ky,w=kw2,h=kh2}
  key(ui,yr,cf.yes,false,inside(mx,my,yr),red);hit(ui,yr,function() st.confirm=nil;cf.fn() end,'confirm_yes')
  key(ui,nr2,T('MailCancel','CANCEL'),false,inside(mx,my,nr2),P.muted);hit(ui,nr2,function() st.confirm=nil end,'confirm_no')
  return
 end
 -- Status line for a few seconds (sending has its own scene).
 local lr=Mail.lastResult
 if Mail.status and now()-Mail.statusAt<5 and not st.anim and not (lr and (lr.op=='Send' or lr.op=='Announce') and now()-lr.at<5) then
  local s=Mail.status;local c=Mail.statusOk and P.phosphor or red
  line(ui,s,pane.x+16,pane.y+pane.h-math.max(28,lh()+12)-12-lh()-6,pane.w-32,c)
 end
end
function C.Click(ui,x,y)
 -- A click on a text box focuses it (the PDA holds the mouse while open).
 for _,e in pairs(C.fields) do
  if e:isVisible() and inside(x,y,e._rect) then pcall(function() e:focus() end);return true end
 end
 for _,h in ipairs(ui._mailHits or {}) do
  if inside(x,y,h.r) then PDA.Sound('Key');pcall(h.fn,ui);return true end
 end
 return false
end
pcall(require,'PRPGE_PDAPlayerTrade')   -- 1.0.12: live trades
PRPGE_PDAContacts=C
return C
