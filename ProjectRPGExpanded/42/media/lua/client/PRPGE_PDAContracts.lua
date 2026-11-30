-- Survivor PDA: Operations > A-LIFE CONTRACTS. Your jobs for the people of Project A-Life: on the left every contract
-- (who, which group, what, where, how far and which way from where you stand, its state); on the right the chosen one:
-- the story so far as steps (the message, the meeting, the job, reporting back), the place, a big pointer, the reward
-- and DROP (asks first). Nothing is decided here: the jobs come from PRPGE_ALifeJobsServer through PRPGE_ALifeJobsClient.
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local TC=require 'PRPGE_TradersClient'
local JC=require 'PRPGE_ALifeJobsClient'
local Sex=require 'PRPGE_ALifeSex'
local V={sel=nil,confirm=nil,filt='open'}
local P=PDA.P
local amber={1,.70,.26};local red={1,.36,.30};local gold={1,.83,.40};local blue={.45,.78,1};local green={.40,.95,.55}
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
-- words wrapped to a width (kept between frames: the page draws every frame); js[i] is the word with what comes before it
local wraps,nwraps={},0
local function wrap(s,maxW,font)
 s=tostring(s);local k=s..'|'..math.floor(maxW)..'|'..tostring(font)..'|'..ts();if wraps[k] then return wraps[k] end
 local out,cur={},'';local ws,js=Words.Split(s)
 for i,w in ipairs(ws) do local t=cur=='' and w or (cur..js[i]);if width(t,font)>maxW and cur~='' then out[#out+1]=cur;cur=w else cur=t end end
 if cur~='' then out[#out+1]=cur end
 if nwraps>200 then wraps,nwraps={},0 end;wraps[k]=out;nwraps=nwraps+1;return out
end
local function inside(x,y,r) return r and x>=r.x and y>=r.y and x<r.x+r.w and y<r.y+r.h end
local icons={}
local function glyph(ui,name,x,y,s,c,a)
 if icons[name]==nil then icons[name]=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_Info'..name..'.png') or false end
 if icons[name] then ui:drawTextureScaled(icons[name],x,y,s,s,a or 1,c[1],c[2],c[3]) end
end
local function hit(ui,r,fn) ui._opHits=ui._opHits or {};ui._opHits[#ui._opHits+1]={r=r,fn=fn} end
local function key(ui,r,label,c,mx,my,fn)
 local hov=inside(mx,my,r);c=c or P.accent
 Skin.Rounded(ui,r.x,r.y,r.w,r.h,6,hov and P.button or P.screen,1);ui:drawRectBorder(r.x,r.y,r.w,r.h,hov and .8 or .4,c[1],c[2],c[3])
 local w=math.min(width(label),r.w-8);line(ui,label,r.x+(r.w-w)/2,r.y+(r.h-lh())/2,r.w-8,c)
 if fn then hit(ui,r,fn) end
end
V.ICON={supply='Parcel',resupply='Trader',bounty='Kills',clear='Danger',escort='Heart',courier='Mail',patrol='Walk',scout='Map',defend='Danger',recover='Parcel'}
V.COL={invited=blue,offered=blue,active=P.accent,ready=green,done=gold,failed=red,declined=P.muted,lapsed=P.muted}
V.TRACK={.86,.42,1}   -- 1.0.11 (user): the contract followed on the HUD has its own colour (no state uses violet)
function V.Tracked(j) local Hd=PRPGE_ALifeJobsHUD;local x=Hd and Hd.Tracked and Hd.Tracked();return type(x)=='table' and not x.trader and x.id==j.id end
local function open(j) return j.st=='invited' or j.st=='offered' or j.st=='active' or j.st=='ready' end
local function vars(j)
 local t=j.target or {};local g=j.giver or {}
 return {_N=g.fem,_T=t.fem,_P=Sex.Player(),NAME=g.name or '?',GROUP=g.fn or '?',TARGET=t.name or '',TGROUP=t.fn or '',PLACE=(JC.Place and JC.Place(j)) or t.place or g.place or '',
  ITEM=j.item and TC.ItemName(j.item.t) or '',N=tostring(j.item and j.item.n or j.zn or t.n or ''),GOT=tostring(j.got or 0),LEFT=tostring(j.kind=='patrol' and math.max(0,(tonumber(j.zn) or 0)-(tonumber(j.got) or 0)) or t.left or t.n or ''),MONEY='$'..tostring(j.pay or 0)}
end
local function fill(s,v) return Sex.Fill(s,v) end   -- [NAME] and the {N:his|her} forms
-- the job stays a secret until it is accepted: before that only who wants to see you (the mail says nothing more, and
-- what they told you in person is not written down until you said yes)
function V.Hidden(j)
 if j.due~=nil or j.st=='done' or j.st=='ready' then return false end
 for _,e in ipairs(type(j.log)=='table' and j.log or {}) do if e.e=='accept' then return false end end
 return true
end
function V.Title(j)
 if V.Hidden(j) then return fill(j.st=='offered' and T('ALJP_title_answer','Answer [NAME]') or T('ALJP_title_meet','Meet [NAME]'),vars(j)) end
 return fill(T('ALJP_title_'..j.kind,j.kind),vars(j))
end
function V.Icon(j) return V.Hidden(j) and 'Contract' or (V.ICON[j.kind] or 'Contract') end
function V.State(j) return T('ALJP_st_'..tostring(j.st),tostring(j.st)) end
-- distance and way from the survivor to (x, y): the world's north is up-right on screen in the game's view
local function from(x,y)
 local p=getSpecificPlayer and getSpecificPlayer(0);if not (p and x and y) then return nil end
 local ok,px,py=pcall(function() return p:getX(),p:getY() end);if not ok then return nil end
 local dx,dy=x-px,y-py;local d=math.sqrt(dx*dx+dy*dy)
 local dirs={'E','SE','S','SW','W','NW','N','NE'}
 local ang=math.atan2(dy,dx);local i=math.floor((ang/(math.pi/4))+.5);i=i-math.floor(i/8)*8
 return d,dirs[i+1],dx,dy
end
local function distText(d) if not d then return '' end;if d<1000 then return tostring(math.floor(d))..' m' end;return string.format('%.1f km',d/1000) end
-- a pointer: dots growing toward the place, as the game's view shows it (screen x = dx - dy, screen y = (dx + dy) / 2)
local function pointer(ui,cx,cy,rad,dx,dy,c,t)
 Skin.Rounded(ui,cx-rad,cy-rad,rad*2,rad*2,rad,c,.5);Skin.Rounded(ui,cx-rad+2,cy-rad+2,rad*2-4,rad*2-4,rad-2,{.01,.03,.02},1)
 if not dx then return end
 -- the HUD pointer's own rule (also Viewpoint's first / third person views: straight ahead is up)
 local Hd=PRPGE_ALifeJobsHUD;local p=getSpecificPlayer and getSpecificPlayer(0);local sx,sy
 if Hd and Hd.Dir and p then sx,sy=Hd.Dir(p,dx,dy)
 else sx,sy=dx-dy,(dx+dy)/2;local l=math.sqrt(sx*sx+sy*sy);if l<.001 then sx=nil else sx,sy=sx/l,sy/l end end
 if not sx then Skin.Rounded(ui,cx-5,cy-5,10,10,5,c,1);return end
 local pulse=PDA.Animated and PDA.Animated() and (.6+.4*math.sin((t or 0)*4)) or 1
 for k=1,7 do local f=k/7;local s=3+f*7;local px,py=cx+sx*rad*.85*f,cy+sy*rad*.85*f;Skin.Rounded(ui,px-s/2,py-s/2,s,s,s/2,c,(.35+.65*f)*pulse) end
end
function V.Render(ui,r,mx,my)
 JC.Sync(false)
 local jobs=JC.state.jobs or {};local t=now()
 -- OPEN / COMPLETED / FAILED / ALL
 local function inFilter(j) local f=V.filt;if f=='all' then return true end;if f=='open' then return open(j) end;if f=='done' then return j.st=='done' end;return j.st=='failed' or j.st=='lapsed' or j.st=='declined' end
 local list={};for _,j in ipairs(jobs) do if inFilter(j) then list[#list+1]=j end end
 table.sort(list,function(a,b) local oa,ob=open(a) and 0 or 1,open(b) and 0 or 1;if oa~=ob then return oa<ob end;return (a.id or 0)>(b.id or 0) end)
 local lw0=math.floor(r.w*.40);local ch=lh()+12;local cw=math.floor((lw0-18)/4)
 local nOpen,nDone,nFail=0,0,0;for _,j in ipairs(jobs) do if open(j) then nOpen=nOpen+1 elseif j.st=='done' then nDone=nDone+1 elseif j.st=='failed' or j.st=='lapsed' or j.st=='declined' then nFail=nFail+1 end end
 for i,f in ipairs({{'open','ALJA_fopen','OPEN',nOpen,P.accent},{'done','ALJA_fdone','COMPLETED',nDone,gold},{'failed','ALJA_ffailed','FAILED',nFail,red},{'all','ALJA_fall','ALL',#jobs,blue}}) do
  local fr={x=r.x+10+(i-1)*(cw+6),y=r.y+6,w=cw,h=ch};local on=V.filt==f[1];local c=f[5]
  Skin.Rounded(ui,fr.x,fr.y,fr.w,fr.h,ch/2,on and {c[1]*.22,c[2]*.22,c[3]*.22} or inside(mx,my,fr) and P.button or P.screen,1)
  ui:drawRectBorder(fr.x,fr.y,fr.w,fr.h,on and .9 or .35,c[1],c[2],c[3])
  local lab=T(f[2],f[3])..' '..f[4];local w=math.min(width(lab),fr.w-10);line(ui,lab,fr.x+(fr.w-w)/2,fr.y+6,fr.w-10,on and c or P.muted)
  local id=f[1];hit(ui,fr,function() V.filt=id;V.sel=nil;V.confirm=nil end)
 end
 -- CLEAR: the finished contracts of this filter out of the list (asks once more)
 local nc=V.filt=='done' and nDone or V.filt=='failed' and nFail or (nDone+nFail)
 local AL=PRPGE_PDAALife
 if nc>0 and V.filt~='open' and AL and AL.Sure then
  local what=V.filt=='done' and 'done' or V.filt=='failed' and 'failed' or 'closed'
  local lab=(what=='done' and T('ALJA_cleandone','CLEAR COMPLETED')) or (what=='failed' and T('ALJA_cleanfailed','CLEAR FAILED')) or T('ALJA_cleanall','CLEAR FINISHED')
  local kw=math.min(280,r.w*.3);AL.Sure(ui,'cclean',{x=r.x+r.w-10-kw,y=r.y+6,w=kw,h=ch},lab..' ('..nc..')',T('ALJA_cleansure','CLEAR? (click again)'),red,mx,my,function() AL.Clean(what);V.sel=nil end)
 end
 r={x=r.x,y=r.y+ch+10,w=r.w,h=r.h-ch-10}
 if #list==0 and #jobs>0 then
  for i,s in ipairs(wrap(T('ALJA_nothere','Nothing here. Pick another filter.'),r.w*.5)) do local w=math.min(width(s),r.w*.5);line(ui,s,r.x+r.w/2-w/2,r.y+60+(i-1)*(lh()+4),r.w*.5,P.muted) end
  return
 end
 if #list==0 then
  glyph(ui,'Survived',r.x+r.w/2-40,r.y+40,80,P.muted)
  for i,s in ipairs(wrap(T('ALJP_empty','No contracts yet. People of this world who trust you will write to you on SURVIVOR.NET. You can also ask friendly people in person: "Got any work for me?"'),r.w*.6)) do
   local w=math.min(width(s),r.w*.6);line(ui,s,r.x+r.w/2-w/2,r.y+140+(i-1)*(lh()+4),r.w*.6,P.muted)
  end
  return
 end
 if not V.sel then V.sel=list[1].id end
 local sel=nil;for _,j in ipairs(list) do if j.id==V.sel then sel=j end end;if not sel then sel=list[1];V.sel=sel.id end
 local lw=math.floor(r.w*.40);local L={x=r.x+10,y=r.y+8,w=lw,h=r.h-16};local R={x=L.x+lw+10,y=L.y,w=r.x+r.w-10-(L.x+lw+10),h=L.h}
 -- the list
 local rh=lh()*3+22;local y=L.y
 for _,j in ipairs(list) do
  if y+rh>L.y+L.h then break end
  local rr={x=L.x,y=y,w=L.w,h=rh};local on=j.id==V.sel;local c=V.COL[j.st] or P.accent;local trk=V.Tracked(j);if trk then c=V.TRACK end
  Skin.Rounded(ui,rr.x,rr.y,rr.w,rr.h,8,on and P.buttonHover or inside(mx,my,rr) and P.button or P.screen,1)
  ui:drawRectBorder(rr.x,rr.y,rr.w,rr.h,on and .9 or .35,c[1],c[2],c[3])
  if trk then Skin.Rounded(ui,rr.x,rr.y,rr.w,rr.h,8,c,.10);Skin.Rounded(ui,rr.x,rr.y+4,5,rr.h-8,2,c,1);ui:drawRectBorder(rr.x+1,rr.y+1,rr.w-2,rr.h-2,.9,c[1],c[2],c[3]) end
  local is=rh-20;glyph(ui,V.Icon(j),rr.x+10,rr.y+10,is,open(j) and c or P.muted)
  local tx=rr.x+is+20;local tw=rr.w-is-30
  line(ui,V.Title(j),tx,rr.y+6,tw*.70,open(j) and P.text or P.muted)
  local st=V.State(j);local sw=math.min(width(st)+14,tw*.32);Skin.Rounded(ui,rr.x+rr.w-sw-8,rr.y+6,sw,lh()+4,(lh()+4)/2,{c[1]*.2,c[2]*.2,c[3]*.2},1);line(ui,st,rr.x+rr.w-sw-1,rr.y+8,sw-12,c)
  local g=j.giver or {};line(ui,tostring(g.name or '?')..'  -  '..tostring(g.fn or ''),tx,rr.y+8+lh(),tw,P.muted)
  if open(j) then local gx,gy=JC.Goal(j);local d,dir=from(gx,gy);local _,_,what=JC.Goal(j);if d then line(ui,distText(d)..'  '..T('ALJP_dir_'..dir,dir)..'   '..tostring(JC.Place and JC.Place(j,what) or g.place or ''),tx,rr.y+10+lh()*2,tw,blue) end
  else line(ui,j.why and fill(T('ALJP_why_'..j.why,j.why),vars(j)) or '',tx,rr.y+10+lh()*2,tw,j.st=='failed' and red or P.muted) end
  local id=j.id;hit(ui,rr,function() V.sel=id;V.confirm=nil end)
  y=y+rh+6
 end
 -- the chosen contract
 local j=sel;local c=V.COL[j.st] or P.accent;local v=vars(j);if V.Tracked(j) then c=V.TRACK end
 PDA.Panel(ui,R.x,R.y,R.w,R.h,c)
 local x0=R.x+16;local w0=R.w-32;y=R.y+12
 glyph(ui,V.Icon(j),x0,y,lh(UIFont.Medium)+8,c)
 line(ui,V.Title(j),x0+lh(UIFont.Medium)+16,y+2,w0-lh(UIFont.Medium)-16,c,UIFont.Medium);y=y+lh(UIFont.Medium)+14
 line(ui,T('ALJP_from','From')..': '..tostring(j.giver.name)..'  ('..tostring(j.giver.fn)..')',x0,y,w0,P.text);y=y+lh()+4
 -- what they want, in their words
 local desc=V.Hidden(j) and (j.st=='offered' and T('ALJP_desc_answer','') or T('ALJP_desc_meet','')) or T('ALJP_desc_'..j.kind,'')
 for _,s in ipairs(wrap(fill(desc,v),w0)) do line(ui,s,x0,y,w0,P.muted);y=y+lh()+2 end
 y=y+8
 -- the steps of the story
 local steps={{'ALJP_step_msg',true},{'ALJP_step_meet',j.st~='invited'},{V.Hidden(j) and 'ALJP_step_job_hidden' or 'ALJP_step_job_'..j.kind,j.st=='ready' or j.st=='done'},{'ALJP_step_back',j.st=='done'}}
 for i,s in ipairs(steps) do
  local done=s[2] and j.st~='failed';local cur=not done and (i==1 or steps[i-1][2]) and open(j)
  local col=done and green or cur and amber or P.muted
  Skin.Rounded(ui,x0,y+2,lh()-2,lh()-2,(lh()-2)/2,done and col or {.02,.04,.03},1);ui:drawRectBorder(x0,y+2,lh()-2,lh()-2,.8,col[1],col[2],col[3])
  line(ui,fill(T(s[1],''),v),x0+lh()+8,y,w0-lh()-8,cur and P.text or col);y=y+lh()+6
 end
 if not V.Hidden(j) and (j.kind=='supply' or j.kind=='resupply') then line(ui,T('ALJP_carried','Handed over')..': '..tostring(j.got or 0)..' / '..tostring(j.item and j.item.n or 0)..'  '..v.ITEM,x0,y,w0,P.text);y=y+lh()+6 end
 if not V.Hidden(j) and j.kind=='defend' and j.st=='active' and type(j.wv)=='table' then line(ui,fill(T('TRW_wave','Wave: [G] / [K] down'),{G=tostring(j.wv.got or 0),K=tostring(j.wv.need or 0)}),x0,y,w0,P.text);y=y+lh()+6 end   -- (1.0.12)
 if not V.Hidden(j) and j.kind=='patrol' then line(ui,T('ALJP_killed','Put down')..': '..tostring(j.got or 0)..' / '..tostring(j.zn or '?')..(j.cleared and ('   '..fill(T('ALJP_takehome','now take them home'),v)) or ''),x0,y,w0,j.cleared and green or P.text);y=y+lh()+6 end
 if not V.Hidden(j) and j.kind=='clear' and j.target then line(ui,T('ALJP_left','Still standing')..': '..tostring(j.target.left or j.target.n or '?')..' / '..tostring(j.target.n or '?'),x0,y,w0,P.text);y=y+lh()+6 end
 y=y+6
 -- where: the place, the distance, the pointer
 if open(j) then
  local gx,gy,what=JC.Goal(j);local d,dir,dx,dy=from(gx,gy)
  local rad=math.min(58,(R.y+R.h-y-80)/2)
  if rad>18 then
   pointer(ui,x0+rad,y+rad,rad,dx,dy,c,t)
   local tx=x0+rad*2+16;local tw2=w0-rad*2-16
   line(ui,fill(T('ALJP_goal_'..what,what),v),tx,y+rad-lh()*1.6,tw2,P.muted)
   line(ui,((what=='giver' or what=='patrol' or what=='phome') and (tostring(j.giver.name)..', '..tostring(j.giver.place or ''))) or (JC.Place and JC.Place(j,what)) or j.giver.place or '',tx,y+rad-lh()*.5,tw2,P.text,UIFont.Medium)
   if d then line(ui,distText(d)..'  '..T('ALJP_dir_'..dir,dir),tx,y+rad+lh()*.8,tw2,blue) end
   do   -- (1.0.12 A-Life reports) the person of this step: on the way / step back / radio, or their radio answer
    local rd=JC.radio;local s=nil
    if rd and rd.id==j.id and now()-rd.at<20 and rd.text~='' then s=fill(T('ALJR_said','[NAME] on the radio'),{NAME=rd.name})..': '..rd.text
    elseif what=='giver' or what=='target' or what=='patrol' then local Hd=PRPGE_ALifeJobsHUD;s=Hd and Hd.MeetText and Hd.MeetText(j) end
    if s then line(ui,s,tx,y+rad+lh()*2,tw2,amber) end
   end
   y=y+rad*2+10
  end
 elseif j.why then line(ui,fill(T('ALJP_why_'..j.why,j.why),vars(j)),x0,y,w0,j.st=='failed' and red or P.muted);y=y+lh()+8 end
 -- the reward and the time left
 local rw=T('ALJP_reward','Reward')..': $'..tostring(j.pay or 0)..'  +'..tostring(j.xp or 0)..' XP'..(j.box and ('  + '..T('ALJP_box','a Mystery Box')) or '')
 if V.Hidden(j) and not j.met then rw=T('ALJP_reward','Reward')..': '..T('ALJP_reward_hidden','told in person') end
 line(ui,rw,x0,R.y+R.h-lh()*2-28,w0*.7,gold)
 local due=(j.st=='active') and j.due or ((j.st=='invited' or j.st=='offered') and j.inv) or nil
 if due and JC.state.now then local h=math.max(0,(tonumber(due) or 0)-(tonumber(JC.state.now) or 0));line(ui,T('ALJP_due','Time left')..': '..tostring(math.floor(h))..' h',x0,R.y+R.h-lh()-20,w0*.6,h<12 and red or P.muted) end
 if open(j) then
  -- follow it on the HUD and the world map (one job at a time)
  local Hd=PRPGE_ALifeJobsHUD;local on=Hd and Hd.Tracked and Hd.Tracked() and Hd.Tracked().id==j.id
  local tr={x=R.x+R.w-16-150-10-150,y=R.y+R.h-16-lh()-14,w=150,h=lh()+14}
  key(ui,tr,on and T('ALJP_tracking','TRACKING') or T('ALJP_track','TRACK'),on and V.TRACK or blue,mx,my,function() if Hd then Hd.Set(on and 0 or j.id) end end)
  local kr={x=R.x+R.w-16-150,y=R.y+R.h-16-lh()-14,w=150,h=lh()+14}
  if V.confirm and t-V.confirm>4 then V.confirm=nil end
  key(ui,kr,V.confirm and T('ALJP_dropsure','DROP? (again)') or T('ALJP_drop','DROP'),red,mx,my,function() if V.confirm then V.confirm=nil;JC.Ask('Drop',{id=j.id}) else V.confirm=now() end end)
  if type(j.mt)=='table' and j.mt.r then   -- (1.0.12 A-Life reports) call them: the same talk, no body needed
   local act=j.mt.r;local rk={x=tr.x-10-150,y=tr.y,w=150,h=tr.h}
   key(ui,rk,T('ALJR_key','RADIO'),gold,mx,my,function() JC.Ask('Radio',{id=j.id,act=act}) end)
  end
 end
end
PRPGE_PDAContracts=V
return V
