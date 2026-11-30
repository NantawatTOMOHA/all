local Words=require 'PRPGE_Words'   -- 1.0.1: Chinese line breaks
local Skin=require 'PRPGE_Skin'
local A=require 'PRPGE_AscensionCore'
local L=require 'PRPGE_Localization'
local Client=require 'PRPGE_PrestigeClient'
local P={}
local function inside(x,y,r) return r and x>=r.x and y>=r.y and x<r.x+r.w and y<r.y+r.h end
local function text(ui,s,x,y,c,font) ui:drawText(s,x,y,c[1],c[2],c[3],1,font or UIFont.Small) end
local fg=Skin.TEXT;local muted=Skin.MUTED;local gold={1,.77,.36}
local function wrap(ui,s,x,y,w,c)
 local line='';local lh=getTextManager():MeasureStringY(UIFont.Small,'Ag')+4
 local ws,js=Words.Split(s)
 for i,word in ipairs(ws) do
  local candidate=line=='' and word or line..js[i]
  if line~='' and getTextManager():MeasureStringX(UIFont.Small,candidate)>w then text(ui,line,x,y,c);y=y+lh;line=word else line=candidate end
 end
 if line~='' then text(ui,line,x,y,c);y=y+lh end
 return y
end
local function box(ui,r,c) local red,green,blue=Skin.Neutral(c[1],c[2],c[3]);ui:drawRect(r.x,r.y,r.w,r.h,1,red,green,blue);Skin.Decor(ui,r.x,r.y,r.w,r.h,nil,.45) end
local function button(ui,r,label,enabled,action)
 r.action=action;r.enabled=enabled
 ui._prestigeRects[#ui._prestigeRects+1]=r
 box(ui,r,enabled and {.15,.20,.25} or {.07,.09,.11})
 ui:drawRect(r.x,r.y+r.h-2,r.w,2,1,enabled and .94 or .22,enabled and .65 or .25,enabled and .27 or .28)
 local c=enabled and fg or muted
 ui:drawTextCentre(label,r.x+r.w/2,r.y+8,c[1],c[2],c[3],1,UIFont.Small)
end
-- v0.10.97: the prestige window is information only (opened by the button, or by a prestige node that cannot be
-- activated now). Activation has its own window, opened only by clicking a node that is ready.
function P.Open(ui,id)
 ui._prestigeOpen=true;ui._prestigeMode='info';ui._prestigeStep=nil;ui._prestigeSelected=id or ui._prestigeSelected
 if ui._prestigeSelected and not A.DEFS[ui._prestigeSelected] then ui._prestigeSelected=nil end
 ui._prestigeScroll=ui._prestigeScroll or 0;ui._prestigeConfirm=nil;ui.isPanning=false
end
function P.OpenActivate(ui,id)
 if not A.DEFS[id] then return false end
 ui._prestigeOpen=true;ui._prestigeMode='activate';ui._prestigeStep=1;ui._prestigeActivateId=id;ui._prestigeConfirm=nil;ui.isPanning=false
 return true
end
local red={.96,.44,.38}
local function ready(state,id) return A.CanBuy(state,id) or A.CanBuyLegacy(state,id) end
function P.RenderActivate(ui,state)
 ui._prestigeRects={}
 local id=ui._prestigeActivateId;local d=A.DEFS[id]
 if not d or not ready(state,id) then ui._prestigeOpen=false;ui._prestigeMode=nil;return end   -- no longer possible
 local legacy=A.CanBuyLegacy(state,id) and not A.CanBuy(state,id)
 local w=math.min(680,ui.width-28);local x=(ui.width-w)/2;local lh=getTextManager():MeasureStringY(UIFont.Small,'Ag')+4
 ui:drawRect(0,0,ui.width,ui.height,.90,0,0,0)
 local function body(dry,y0)
  local function wr(s,yy,c,ind) if dry then local n=math.max(1,math.ceil(getTextManager():MeasureStringX(UIFont.Small,s)/(w-60-(ind or 0)))) return yy+n*lh end;return wrap(ui,s,x+28+(ind or 0),yy,w-60-(ind or 0),c) end
  local y=y0
  if ui._prestigeStep==1 then
   y=wr(L.Get('PrestigeGainHeader'),y,gold)
   for _,line in ipairs(A.BenefitLines(id)) do y=wr('+  '..line,y+2,fg,12) end
   if legacy then y=wr(L.Get('PrestigeLegacyConfirm'),y+14,fg)
   else
    y=wr(L.Get('PrestigeLoseHeader'),y+14,red)
    for _,k in ipairs({'PrestigeLose1','PrestigeLose2','PrestigeLose3'}) do y=wr('-  '..L.Get(k),y+2,fg,12) end
    y=wr(L.Get('PrestigeKeepHeader'),y+14,muted)
    for _,k in ipairs({'PrestigeKeep1','PrestigeKeep2','PrestigeKeep3'}) do y=wr('*  '..L.Get(k),y+2,muted,12) end
   end
  else
   y=wr(L.Get('PrestigeLastWarning'),y,red)
  end
  return y
 end
 local top=112;local h=math.min(ui.height-28,body(true,top)-0+80+20);local y=(ui.height-h)/2
 box(ui,{x=x,y=y,w=w,h=h},{.03,.045,.065});ui:drawRectBorder(x,y,w,h,1,.77,.56,.24)
 text(ui,L.Get('PrestigeActivateTitle'),x+28,y+16,gold,UIFont.Medium)
 local tex=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_Apex_'..d.track..'.png')
 if tex then ui:drawTextureScaled(tex,x+28,y+48,56,56,1,1,.88,.61) end
 text(ui,L.NodeTitle(id),x+96,y+56,gold,UIFont.Medium)
 text(ui,L.Class(d.left)..' + '..L.Class(d.right),x+96,y+82,muted)
 body(false,y+top)
 local bw=(w-72)/2
 button(ui,{x=x+28,y=y+h-56,w=bw,h=38},L.Get('Cancel'),true,'cancel')
 button(ui,{x=x+44+bw,y=y+h-56,w=bw,h=38},L.Get(ui._prestigeStep==1 and 'PrestigeActivateBtn' or 'PrestigeConfirmBtn'),not Client.pending,ui._prestigeStep==1 and 'step2' or 'confirm')
end
function P.Render(ui,state)
 if ui._prestigeMode=='activate' then return P.RenderActivate(ui,state) end
 ui._prestigeRects={}
 local w=math.min(1080,ui.width-28);local h=math.min(720,ui.height-28);local x=(ui.width-w)/2;local y=(ui.height-h)/2
 ui:drawRect(0,0,ui.width,ui.height,.88,0,0,0)
 box(ui,{x=x,y=y,w=w,h=h},{.028,.043,.062})
 ui:drawRectBorder(x,y,w,h,1,.33,.31,.26)
 text(ui,L.Get('Prestige'),x+20,y+15,gold,UIFont.Medium)
 button(ui,{x=x+w-132,y=y+10,w=116,h=34},L.Get('Close'),true,'close')
 local left={x=x+16,y=y+62,w=224,h=h-80}
 local details={x=x+w-256,y=y+62,w=240,h=h-80}
 local list={x=left.x+left.w+12,y=y+62,w=details.x-(left.x+left.w)-24,h=h-80}
 box(ui,left,{.045,.065,.085});box(ui,details,{.045,.065,.085})
 text(ui,L.Get('PrestigeRank'),left.x+14,left.y+14,muted)
 text(ui,tostring(A.Rank(state)),left.x+14,left.y+36,gold,UIFont.Large)
 if A.Points(state)>0 then text(ui,L.Get('PrestigePoints')..': '..A.Points(state),left.x+14,left.y+86,fg) end   -- v0.10.92: only a point left from before
 local kept,lost=0,0;local ownedIds={}
 for id,on in pairs((state.prestige or {}).nodes or {}) do if on==true and A.DEFS[id] and A.DEFS[id].kind=='prestige' then kept=kept+1;ownedIds[#ownedIds+1]=id end end
 for id,on in pairs(state.nodes or {}) do if on==true and id~='Start' and not (A.DEFS[id] and A.DEFS[id].kind=='prestige') then lost=lost+1 end end
 ui._prestigeOwnership={kept=kept,lost=lost,ids=ownedIds}
 local v={x=left.x,y=left.y+116,w=left.w,h=math.max(60,left.h-178)};ui._prestigeInfoViewport=v
 local scroll=ui._prestigeInfoScroll or 0;ui:setStencilRect(v.x,v.y,v.w,v.h)
 local ty=wrap(ui,string.format(L.Get('PrestigeKept'),kept),left.x+14,v.y-scroll,left.w-28,gold)
 ty=wrap(ui,string.format(L.Get('PrestigeLost'),lost),left.x+14,ty+6,left.w-28,muted)
 ty=wrap(ui,L.Get('PrestigeIntro'),left.x+14,ty+16,left.w-28,muted)
 ty=wrap(ui,L.Get('PrestigeFreeChoice'),left.x+14,ty+16,left.w-28,fg)
 if Client.message then ty=wrap(ui,Client.message,left.x+14,ty+16,left.w-28,gold) end
 ui:clearStencilRect();ui._prestigeInfoMax=math.max(0,ty+scroll-v.y-v.h)
 ui._prestigeInfoScroll=math.min(scroll,ui._prestigeInfoMax)
 if ui._prestigeInfoMax>0 then
  local handle=math.max(20,v.h*v.h/(v.h+ui._prestigeInfoMax))
  ui:drawRect(v.x+v.w-4,v.y+(v.h-handle)*ui._prestigeInfoScroll/ui._prestigeInfoMax,3,handle,1,.5,.43,.29)
 end
 local retry=Client.pending and (getTimestampMs and getTimestampMs() or 0)-(Client.sentAt or 0)>=8000
 -- v0.10.92: no separate reset key (a profession is activated directly); only a retry while a request waits
 if retry then button(ui,{x=left.x+12,y=left.y+left.h-50,w=left.w-24,h=36},L.Get('PrestigeRetry'),true,'retry') end
 ui._prestigeList=list
 -- All entries are actual permanent professions; retired supports have no definitions.
 local ids={};for _,id in ipairs(A.ORDER) do if A.DEFS[id].kind=='prestige' then ids[#ids+1]=id end end
 table.sort(ids,function(a,b) local pa=((state.prestige or {}).nodes or {})[a]==true;local pb=((state.prestige or {}).nodes or {})[b]==true;if pa~=pb then return pa end;return a<b end)
 ui._prestigeListIds=ids
 ui._prestigeMaxScroll=math.max(0,#ids*70-list.h)
 ui._prestigeScroll=math.max(0,math.min(ui._prestigeScroll or 0,ui._prestigeMaxScroll))
 ui:setStencilRect(list.x,list.y,list.w,list.h)
 for i,id in ipairs(ids) do
  local d=A.DEFS[id];local ry=list.y+(i-1)*70-ui._prestigeScroll
  if ry+66>=list.y and ry<list.y+list.h then
   local r={x=list.x,y=ry,w=list.w,h=66}
   local owned=((state.prestige or {}).nodes or {})[id]==true
   box(ui,r,ui._prestigeSelected==id and {.16,.15,.12} or {.055,.078,.103})
   local tex=getTexture('media/ui/RPGSkillTreeExpanded/'..(d.stage==2 and ('PRPGE_Apex_'..d.track..(owned and '' or '_Inactive')..'.png') or 'PRPGE_UI_Prestige.png'))
   if tex then ui:drawTextureScaled(tex,r.x+4,r.y+7,48,48,1,owned and 1 or .43,owned and .87 or .45,owned and .60 or .48) end
   wrap(ui,L.NodeTitle(id),r.x+58,r.y+7,r.w-68,owned and gold or muted)
   text(ui,L.Get(owned and 'PrestigeOwnedStatus' or (A.CanBuy(state,id) or A.CanBuyLegacy(state,id)) and 'PrestigeAvailableStatus' or 'PrestigeUnownedStatus'),r.x+58,r.y+44,owned and {.31,.86,.70} or muted)
   local hit={x=r.x,y=math.max(ry,list.y),w=r.w,h=math.min(ry+66,list.y+list.h)-math.max(ry,list.y),action=id,enabled=true}
   ui._prestigeRects[#ui._prestigeRects+1]=hit
  end
 end
 ui:clearStencilRect()
 if ui._prestigeMaxScroll>0 then
  local handle=math.max(28,list.h*list.h/(#ids*70))
  ui:drawRect(list.x+list.w-3,list.y+(list.h-handle)*ui._prestigeScroll/ui._prestigeMaxScroll,3,handle,1,.64,.47,.24)
 end
 local selected=ui._prestigeSelected and A.DEFS[ui._prestigeSelected]
 if selected then
  if ui._prestigeDetailId~=ui._prestigeSelected then ui._prestigeDetailScroll=0;ui._prestigeDetailId=ui._prestigeSelected end
  local scroll=ui._prestigeDetailScroll or 0
  ui._prestigeDetailViewport={x=details.x,y=details.y,w=details.w,h=details.h-76}
  ui:setStencilRect(details.x,details.y,details.w,details.h-76)
  local dx=details.x+14;local dw=details.w-28
  local selectedOwned=((state.prestige or {}).nodes or {})[ui._prestigeSelected]==true
  local dy=wrap(ui,L.NodeTitle(ui._prestigeSelected),dx,details.y+14-scroll,dw,selectedOwned and gold or muted)
  dy=wrap(ui,L.Get(selectedOwned and 'PrestigeOwnedStatus' or 'PrestigePreviewOnly'),dx,dy+12,dw,selectedOwned and gold or muted)
  dy=wrap(ui,L.Class(selected.left)..' + '..L.Class(selected.right),dx,dy+12,dw,muted)
  for _,line in ipairs(A.BenefitLines(ui._prestigeSelected)) do dy=wrap(ui,line,dx,dy+10,dw,fg) end
  dy=wrap(ui,L.Get('PrestigePermanent'),dx,dy+14,dw,muted)
  if not A.Reached(state,ui._prestigeSelected) and not ((state.prestige or {}).nodes or {})[ui._prestigeSelected] then
   dy=wrap(ui,L.Get('PrestigeReach'),dx,dy+14,dw,gold)
  end
  ui:clearStencilRect()
  ui._prestigeDetailMax=math.max(0,dy+scroll+10-(details.y+details.h-76))
  ui._prestigeDetailScroll=math.max(0,math.min(scroll,ui._prestigeDetailMax))
  if ui._prestigeDetailMax>0 then
   local vh=details.h-76;local handle=math.max(24,vh*vh/(vh+ui._prestigeDetailMax))
   ui:drawRect(details.x+details.w-3,details.y+(vh-handle)*ui._prestigeDetailScroll/ui._prestigeDetailMax,3,handle,1,.64,.47,.24)
  end
  -- v0.10.97: information only - how to activate it, never an activation key here
  if not selectedOwned then wrap(ui,L.Get(ready(state,ui._prestigeSelected) and 'PrestigeReadyHint' or 'PrestigeLockedHint'),details.x+14,details.y+details.h-64,details.w-28,ready(state,ui._prestigeSelected) and gold or muted) end
 else wrap(ui,L.Get('PrestigeSection'),details.x+14,details.y+14,details.w-28,gold) end
end
function P.Down(ui,x,y)
 ui._prestigePressed=nil
 for _,r in ipairs(ui._prestigeRects or {}) do if r.enabled and inside(x,y,r) then ui._prestigePressed=r;break end end
 return true
end
function P.Up(ui,x,y)
 local r=ui._prestigePressed;ui._prestigePressed=nil
 if not r or not inside(x,y,r) then return true end
 local a=r.action
 if a=='close' then ui._prestigeOpen=false
 elseif a=='cancel' then ui._prestigeOpen=false;ui._prestigeMode=nil;ui._prestigeStep=nil
 elseif a=='step2' then ui._prestigeStep=2
 elseif a=='confirm' then
  -- v0.10.97: the node clicked on the tree, checked again; the server checks it once more
  local id=ui._prestigeActivateId;local st=ui._snapshot or {}
  if id and ready(st,id) then Client.Send(ui.player or getSpecificPlayer(0),'Buy',id) end
  ui._prestigeOpen=false;ui._prestigeMode=nil;ui._prestigeStep=nil
 elseif a=='retry' then if ui._prestigeActivateId then Client.Send(ui.player or getSpecificPlayer(0),'Buy',ui._prestigeActivateId) end
 elseif A.DEFS[a] then ui._prestigeSelected=a end
 return true
end
function P.Wheel(ui,delta)
 if ui._prestigeConfirm or ui._prestigeMode=='activate' then return true end
 local mx,my=getMouseX()-ui:getAbsoluteX(),getMouseY()-ui:getAbsoluteY()
 if inside(mx,my,ui._prestigeInfoViewport) then
  ui._prestigeInfoScroll=math.max(0,math.min(ui._prestigeInfoMax or 0,(ui._prestigeInfoScroll or 0)+delta*40));return true
 end
 if inside(mx,my,ui._prestigeDetailViewport) then
  ui._prestigeDetailScroll=math.max(0,math.min(ui._prestigeDetailMax or 0,(ui._prestigeDetailScroll or 0)+delta*40))
  return true
 end
 ui._prestigeScroll=math.max(0,math.min(ui._prestigeMaxScroll or 0,(ui._prestigeScroll or 0)+delta*70))
 return true
end
return P
