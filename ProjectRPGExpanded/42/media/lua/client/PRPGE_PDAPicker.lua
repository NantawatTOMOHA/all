-- Survivor PDA 1.0.8: pick the exact items to hand over, inside the PDA (player reports: a quest took the keychain
-- with the keys; a trader may take the useful car key). Only when more copies are carried than needed, the page opens
-- this popup in front of itself: every copy carried, with its picture, name, condition and where it is; the survivor
-- clicks the ones to give. Items in the hands, worn, attached or holding something cannot be given (the server
-- refuses them too). The list is read when the popup opens and once a second while it is open, never per frame.
-- K.Open{page=..., asked=type, need=n, title=..., onPick=function(ids) end}; the page calls K.Draw(ui,area,mx,my,ctx,hit) last.
local K={open=nil,REFRESH=1}
local function now() return (getTimestampMs and getTimestampMs() or 0)/1000 end
local function T(k,fb) local ok,s=pcall(getText,'UI_PRPGE_'..k);if ok and type(s)=='string' and s~='UI_PRPGE_'..k then return s end;return fb end
local function q(f) local ok,v=pcall(f);return ok and v==true end
-- why a copy cannot be given (nil: it can)
function K.Held(p,it)
 if q(function() return p:isEquipped(it) end) or q(function() return it:isEquipped() end) then return T('PickInHands','in use') end
 if q(function() return p:isAttachedItem(it) end) or q(function() return it:getAttachedSlot()>-1 end) then return T('PickAttached','attached') end
 if instanceof and instanceof(it,'InventoryContainer') and q(function() return it:getItemContainer():isEmpty()==false end) then return T('PickNotEmpty','not empty') end   -- only containers are asked
 return nil
end
local function types(asked)
 local out={asked};local D=PRPGE_TradersData;local g=D and D.SameOf and D.SameOf(asked)
 if g then for _,x in ipairs(g) do if x~=asked then out[#out+1]=x end end end
 return out
end
function K.Scan(p,asked)
 local rows={};local inv=p and p.getInventory and p:getInventory();if not inv then return rows end
 for _,t in ipairs(types(asked)) do
  local ok,l=pcall(function() return inv:getAllTypeRecurse(t) end)
  if ok and l then
   for i=0,l:size()-1 do
    local it=l:get(i);local r={it=it,full=t}
    pcall(function() r.id=it:getID() end)
    pcall(function() r.name=it:getDisplayName() end)
    pcall(function() local m=it:getConditionMax();if m and m>0 then r.cond=math.floor(it:getCondition()/m*100+.5) end end)
    pcall(function() if it:IsDrainable() then r.cond=math.floor(it:getCurrentUsesFloat()*100+.5) end end)
    pcall(function() local c=it:getContainer();local ci=c and c:getContainingItem();r.where=ci and ci:getDisplayName() or nil end)
    r.fav=q(function() return it:isFavorite() end);r.held=K.Held(p,it)
    if r.id then rows[#rows+1]=r end
   end
  end
 end
 -- the ones that can be given first, the most worn first among them
 table.sort(rows,function(a,b) if (a.held==nil)~=(b.held==nil) then return a.held==nil end;return (a.cond or 101)<(b.cond or 101) end)
 return rows
end
function K.Open(o)
 local p=getSpecificPlayer and getSpecificPlayer(0);if not p or type(o)~='table' or not o.asked then return false end
 o.need=math.max(1,math.floor(tonumber(o.need) or 1));o.sel={};o.rows=K.Scan(p,o.asked);o.at=now();o.scroll=0
 K.open=o;return true
end
function K.Close() K.open=nil end
function K.IsOpen() return K.open~=nil end
local function chosen(o) local ids={};for _,r in ipairs(o.rows) do if o.sel[r.id] then ids[#ids+1]=r.id end end;return ids end
-- ctx: the page's drawing kit {P, line, key, lh, inside, width(s,font), icon(ui,type,x,y,s), glyph(ui,name,x,y,s,c,a),
-- skin}; hit(r,fn,id) adds a click area. Drawn last by the page, so it is in front of everything the page drew.
local GREEN,AMBER,RED={.40,.92,.55},{1,.70,.26},{1,.36,.30}
local function condColor(c) if c>=60 then return GREEN elseif c>=25 then return AMBER end;return RED end
function K.Draw(ui,area,mx,my,ctx,hit)
 local o=K.open;if not o then return end
 local t0=now();if o.drawnAt and t0-o.drawnAt>.5 then K.open=nil;return end;o.drawnAt=t0   -- the page was left: closed
 if now()-o.at>=K.REFRESH then
  local p=getSpecificPlayer and getSpecificPlayer(0);o.rows=K.Scan(p,o.asked);o.at=now()
  local keep={};for _,r in ipairs(o.rows) do if o.sel[r.id] and not r.held then keep[r.id]=true end end;o.sel=keep
 end
 local P,lh,Skin=ctx.P,ctx.lh,ctx.skin;local acc=P.accent
 -- the page behind goes dark
 ui:drawRect(area.x,area.y,area.w,area.h,.78,0,0,0)
 local big=lh(UIFont.Medium);local rh=math.max(52,big+lh()+20);local shown=math.min(#o.rows,5)
 local w=math.min(area.w-40,640);local head=big+lh()+30;local kh=lh()+16
 local h=head+math.max(1,shown)*(rh+6)+kh+30
 local x,y=math.floor(area.x+(area.w-w)/2),math.floor(area.y+math.max(10,(area.h-h)/2))
 -- a glow, the PDA surface and its corner frame
 for g=3,1,-1 do ui:drawRectBorder(x-g*3,y-g*3,w+g*6,h+g*6,.10*g,acc[1],acc[2],acc[3]) end
 Skin.Surface(ui,x,y,w,h,acc,10)
 -- header: icon, title, what to pick, the count
 Skin.Rounded(ui,x+8,y+8,w-16,head-12,6,P.screen,.95)
 ui:drawRect(x+8,y+head-6,w-16,2,.8,acc[1],acc[2],acc[3])
 local hs=head-24;ctx.glyph(ui,'Parcel',x+16,y+12,hs,acc,1)
 local n=#chosen(o)
 ctx.line(ui,o.title or T('PickTitle','CHOOSE WHAT TO GIVE'),x+hs+28,y+12,w-hs-150,acc,UIFont.Medium)
 ctx.line(ui,string.format(T('PickHint','Pick %s of %s copies (worn-out first).'),tostring(o.need),tostring(#o.rows)),x+hs+28,y+14+big,w-hs-150,P.muted)
 local cnt=n..' / '..o.need;local cw=96;local full=n>=o.need
 Skin.Rounded(ui,x+w-cw-18,y+16,cw,big+8,6,full and P.buttonHover or P.button,1)
 ui:drawRectBorder(x+w-cw-18,y+16,cw,big+8,.85,acc[1],acc[2],acc[3])
 ctx.line(ui,cnt,x+w-cw-18+(cw-ctx.width(cnt,UIFont.Medium))/2,y+20,cw-8,full and P.text or acc,UIFont.Medium)
 -- the copies
 local top=y+head+6
 local maxScroll=math.max(0,#o.rows-shown);o.scroll=math.max(0,math.min(o.scroll,maxScroll))
 if #o.rows==0 then ctx.line(ui,T('PickNone','You do not carry any.'),x+18,top+10,w-36,P.muted) end
 for k=1,shown do
  local r=o.rows[k+o.scroll];local rr={x=x+12,y=top+(k-1)*(rh+6),w=w-24-(maxScroll>0 and 34 or 0),h=rh}
  local on=o.sel[r.id]==true;local hov=ctx.inside(mx,my,rr) and not r.held
  Skin.Rounded(ui,rr.x,rr.y,rr.w,rr.h,6,on and P.buttonHover or hov and P.button or P.screen,r.held and .55 or 1)
  ui:drawRectBorder(rr.x,rr.y,rr.w,rr.h,on and .95 or hov and .6 or .22,acc[1],acc[2],acc[3])
  if on then ui:drawRect(rr.x,rr.y+4,4,rr.h-8,1,acc[1],acc[2],acc[3]) end
  -- the item picture in a small well
  local s=rh-12;ui:drawRect(rr.x+8,rr.y+6,s,s,.85,P.well[1],P.well[2],P.well[3]);ui:drawRectBorder(rr.x+8,rr.y+6,s,s,.35,acc[1],acc[2],acc[3])
  ctx.icon(ui,r.full,rr.x+8+math.floor(s*.1),rr.y+6+math.floor(s*.1),math.floor(s*.8))
  local tx=rr.x+s+20;local right=rr.x+rr.w-12
  ctx.line(ui,tostring(r.name or r.full),tx,rr.y+6,right-tx-130,r.held and P.muted or P.text,UIFont.Medium)
  -- condition bar, where it is, favourite
  local by=rr.y+10+big;local gs=lh()
  if r.cond then
   local cc=condColor(r.cond);local bw=90
   ui:drawRect(tx,by+gs/2-3,bw,6,1,P.well[1],P.well[2],P.well[3]);ui:drawRect(tx,by+gs/2-3,bw*math.max(0,math.min(1,r.cond/100)),6,1,cc[1],cc[2],cc[3])
   ctx.line(ui,r.cond..'%',tx+bw+6,by,48,cc,nil,.9)
  end
  local lx=tx+(r.cond and 150 or 0)
  ctx.glyph(ui,r.where and 'Weight' or 'Gear',lx,by,gs,P.muted,.9)
  ctx.line(ui,r.where or T('PickMain','main inventory'),lx+gs+4,by,math.max(40,right-lx-gs-130),P.muted,nil,.85)
  if r.fav then ctx.glyph(ui,'Pin',right-120,by,gs,AMBER,1);ctx.line(ui,T('PickFavorite','favorite'),right-116+gs,by,96,AMBER,nil,.85) end
  if r.held then
   ctx.glyph(ui,'Lock',right-110,rr.y+8,big,RED,1);ctx.line(ui,r.held,right-106+big,rr.y+10,106-big,RED,nil,.9)
  else
   -- a selection mark on the right
   local ms=big;local mxp=right-ms;local my0=rr.y+(rr.h-ms)/2
   ui:drawRectBorder(mxp,my0,ms,ms,on and 1 or .45,acc[1],acc[2],acc[3])
   if on then ui:drawRect(mxp+4,my0+4,ms-8,ms-8,1,acc[1],acc[2],acc[3]) end
   hit(rr,function()
    if o.sel[r.id] then o.sel[r.id]=nil
    elseif o.need==1 then o.sel={[r.id]=true}
    elseif #chosen(o)<o.need then o.sel[r.id]=true end
   end,'pick:'..tostring(r.id))
  end
 end
 if maxScroll>0 then
  local sx=x+w-40;local up={x=sx,y=top,w=28,h=kh};local dn={x=sx,y=top+shown*(rh+6)-6-kh,w=28,h=kh}
  ctx.key(ui,up,'^',false,ctx.inside(mx,my,up),acc,o.scroll<=0);ctx.key(ui,dn,'v',false,ctx.inside(mx,my,dn),acc,o.scroll>=maxScroll)
  hit(up,function() o.scroll=o.scroll-1 end,'pick_up');hit(dn,function() o.scroll=o.scroll+1 end,'pick_down')
 end
 -- keys: GIVE (the parcel icon) and CANCEL
 local by=y+h-kh-12;local half=math.floor((w-36)/2)
 local ok={x=x+12,y=by,w=half,h=kh};local no={x=x+24+half,y=by,w=half,h=kh}
 ctx.key(ui,ok,string.format(T('PickGive','GIVE %s'),tostring(n)),n>=1,ctx.inside(mx,my,ok),acc,n<1)
 ctx.glyph(ui,'Parcel',ok.x+12,ok.y+(kh-lh())/2,lh(),n<1 and P.muted or acc,1)
 ctx.key(ui,no,T('MailCancel','CANCEL'),false,ctx.inside(mx,my,no),RED)
 ctx.glyph(ui,'NoLink',no.x+12,no.y+(kh-lh())/2,lh(),RED,1)
 if n>=1 then hit(ok,function() local ids=chosen(o);K.open=nil;pcall(o.onPick,ids) end,'pick_ok') end
 hit(no,function() K.open=nil end,'pick_cancel')
 hit({x=area.x,y=area.y,w=area.w,h=area.h},function() end,'pick_block')   -- last: a click anywhere else does nothing
end
PRPGE_PDAPicker=K
return K
