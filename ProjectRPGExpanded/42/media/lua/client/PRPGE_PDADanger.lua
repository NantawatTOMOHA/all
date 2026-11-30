-- v0.10.47: PDA "World danger" tab. A live read-only page: date, time, day and
-- weather, the danger stage gauge with its countdown, the horde status, the
-- zombie population of the current stage and the whole five-stage timeline.
-- Uses the same data as the original World Danger panel. Presentation only.
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local L=require 'PRPGE_Localization'
local Danger=require 'PRPGE_DangerForce'
local Rules=require 'PRPGE_DangerRules'   -- v0.10.94
local W={}
local P=PDA.P
local amber={1,.70,.26};local red={1,.36,.30}
-- Fixed stage colours (status colours: they never follow the theme).
W.STAGE={{.36,.92,.60},{.83,.78,.34},{1,.65,.25},{.98,.37,.26},{.95,.24,.36}}
local function clamp(v,a,b) return math.max(a,math.min(b,v)) end
local function now() return (getTimestampMs and getTimestampMs() or 0)/1000 end
local function tm() return getTextManager() end
local function ts() return PDA.TextScale and PDA.TextScale() or 1 end
local function width(s,font) return tm():MeasureStringX(font or UIFont.Small,tostring(s))*ts() end
local function lh(font) return tm():MeasureStringY(font or UIFont.Small,'Ag')*ts() end
local function safe(f,default) local ok,v=pcall(f);if ok and v~=nil then return v end;return default end
local function T(key,fallback)
 local ok,s=pcall(getText,'UI_PRPGE_'..key);if ok and type(s)=='string' and s~='UI_PRPGE_'..key then return s end;return fallback
end
local function WD(key,fallback)
 local ok,s=pcall(getText,'UI_RPG_WD_'..key);if ok and type(s)=='string' and s~='UI_RPG_WD_'..key then return s end;return fallback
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
local function right(ui,s,x,y,maxW,c,font,a)
 local w=math.min(width(s,font),maxW);return line(ui,s,x-w,y,maxW,c,font,a)
end
local function centre(ui,s,cx,y,maxW,c,font,a)
 local w=math.min(width(s,font),maxW);return line(ui,s,cx-w/2,y,maxW,c,font,a)
end
local icons={}
local function icon(name)
 if icons[name]==nil then icons[name]=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_Info'..name..'.png') or false end
 return icons[name] or nil
end
W.Icon=icon
local function glyph(ui,name,x,y,s,c,a)
 local t=icon(name);if t then ui:drawTextureScaled(t,x,y,s,s,a or 1,c[1],c[2],c[3]) end
end
local function fmt(n) n=tonumber(n) or 0;if math.abs(n-math.floor(n+.5))<.01 then return tostring(math.floor(n+.5)) end;return string.format('%.1f',n) end
----------------------------------------------------------------------------
-- Data.
----------------------------------------------------------------------------
-- Sampled twice per second (the page draws every frame).
local cache,cacheAt=nil,-100
function W.Data()
 local t0=now();if cache and t0-cacheAt<.5 then return cache end
 cache=W.ReadData();cacheAt=t0;return cache
end
function W.ReadData()
 local d={enabled=safe(Danger.enabled,false)==true,stage=math.max(1,math.min(5,math.floor(tonumber(safe(Danger.stage,1)) or 1)))}
 local hours=math.max(0,tonumber(safe(Danger.worldHours,0)) or 0)
 d.perStage=math.max(1,tonumber(safe(Danger.daysPerStage,1)) or 1)
 d.worldDays=math.floor(hours/24);d.day=d.worldDays+1
 local period=d.perStage*24
 d.forced=Danger.forcedStage and Danger.forcedStage() or nil
 local okd,_,dn=pcall(function() return Danger.difficulty() end);d.difficulty=okd and dn or 2   -- v0.10.92
 if d.enabled and d.stage<5 then
  d.progress=clamp((hours-(d.stage-1)*period)/period,0,1)
  local left=math.max(0,math.ceil(d.stage*period-hours));d.daysLeft=math.floor(left/24);d.hoursLeft=left%24
 else d.progress=d.enabled and 1 or 0;d.daysLeft=0;d.hoursLeft=0 end
 d.stats={};for s=1,5 do d.stats[s]=safe(function() return Danger.stats(s) end,{slow=100,fast=0,sprint=0,health=1,raid=1}) end
 -- v0.10.94: what the danger does to the zombies at every stage (when it controls them).
 d.rules=safe(Rules.Enabled,false)==true
 -- 1.0.7b: a danger control switched off: the world's own values apply (the page says World)
 d.speedOn=safe(function() return require('PRPGE_Settings').Get('DangerZombieSpeed') end,true)~=false
 d.infectionOn=safe(function() return Rules.InfectionOn() end,true)~=false
 d.zr={};for s=1,5 do d.zr[s]=safe(function() return Rules.Values(s) end,nil) end
 -- Horde phase (SP local world, MP mirror) from the shared status helper.
 local ok,M=pcall(require,'PRPGE_StandaloneHUD')
 local st=ok and type(M)=='table' and M.DangerStatus and safe(M.DangerStatus) or {}
 d.phase=st.phase or 'sync';d.spawned=st.spawned or 0;d.total=st.total or 0;d.remaining=st.remaining or '--:--'
 local mp=isMultiplayer and isMultiplayer()
 local raid=ok and type(M)=='table' and (mp and M.raidState or not mp and safe(function() return require('RPG_Shared_HordeRaid').worldState() end)) or nil
 if RPG_HordeHUD and RPG_HordeHUD.statusFor then
  local ok2,label,progress=pcall(RPG_HordeHUD.statusFor,raid,safe(function() return require('RPG_Shared_HordeRaid').worldTime() end,0))
  if ok2 then d.phaseLabel=label;d.phaseProgress=tonumber(progress) or 0 end
 end
 -- Calendar, clock and weather.
 local gt=getGameTime and getGameTime()
 if gt then
  d.hour=safe(function() return gt:getHour() end,0);d.minute=safe(function() return gt:getMinutes() end,0)
  d.date={day=safe(function() return gt:getDay()+1 end,1),month=safe(function() return gt:getMonth()+1 end,1),year=safe(function() return gt:getYear() end,1993)}
 end
 local cm=getClimateManager and safe(getClimateManager)
 if cm then
  d.temperature=safe(function() return cm:getTemperature() end)
  d.rain=safe(function() return cm:getRainIntensity() end)
  d.fog=safe(function() return cm:getFogIntensity() end)
  d.wind=safe(function() return cm:getWindspeedKph() end)
  d.cloud=safe(function() return cm:getCloudIntensity() end)
 end
 local p=getSpecificPlayer and getSpecificPlayer(0)
 d.kills=p and safe(function() return p:getZombieKills() end,0) or 0
 return d
end
local MONTHS={'JAN','FEB','MAR','APR','MAY','JUN','JUL','AUG','SEP','OCT','NOV','DEC'}
function W.DateText(d)
 local dt=d.date or {day=1,month=1,year=1993}
 local m=T('Month'..dt.month,MONTHS[dt.month] or tostring(dt.month))
 return string.format('%02d %s %d',dt.day,m,dt.year)
end
function W.Weather(d)
 if (d.rain or 0)>.15 then return 'Rain',T('WeatherRain','Rain') end
 if (d.fog or 0)>.3 then return 'Cloud',T('WeatherFog','Fog') end
 if (d.cloud or 0)>.5 then return 'Cloud',T('WeatherCloudy','Cloudy') end
 local night=(d.hour or 12)<6 or (d.hour or 12)>=21
 return night and 'Moon' or 'Sun',night and T('WeatherClearNight','Clear night') or T('WeatherClear','Clear')
end
----------------------------------------------------------------------------
-- Drawing helpers.
----------------------------------------------------------------------------
local function panel(ui,r,title,accent,ic)
 PDA.Panel(ui,r.x,r.y,r.w,r.h,accent)
 local c=accent or P.accent
 if ic then glyph(ui,ic,r.x+12,r.y+8,lh()+4,c) end
 line(ui,title,r.x+(ic and 18+lh() or 14),r.y+10,r.w-40,c)
 ui:drawRect(r.x+14,r.y+14+lh(),r.w-28,1,.5,P.edge[1],P.edge[2],P.edge[3])
 return r.y+22+lh()
end
-- Arc drawn as short rects along a circle (no textures needed).
local function arc(ui,cx,cy,r,a0,a1,thick,c,alpha)
 local steps=math.max(6,math.floor(math.abs(a1-a0)*r/5))
 for i=0,steps do
  local a=a0+(a1-a0)*i/steps
  ui:drawRect(cx+math.cos(a)*r-thick/2,cy+math.sin(a)*r-thick/2,thick,thick,alpha or 1,c[1],c[2],c[3])
 end
end
local function bar(ui,x,y,w,h,f,c)
 ui:drawRect(x,y,w,h,1,.03,.06,.045);ui:drawRect(x,y,w*clamp(f,0,1),h,1,c[1],c[2],c[3])
 for i=1,9 do ui:drawRect(x+w*i/10,y,1,h,.3,0,0,0) end
end
----------------------------------------------------------------------------
-- Page.
----------------------------------------------------------------------------
function W.Render(ui)
 local d=W.Data();local t=now();local anim=PDA.Animated()
 local r=PDA.PageRect(ui);local gap=14
 ui._dangerData=d
 local sc=W.STAGE[d.stage];local hot=d.phase=='active'
 local col=hot and red or sc
 local lw=clamp(math.floor(r.w*.26),220,330);local rw=clamp(math.floor(r.w*.28),230,360)
 local mw=r.w-lw-rw-gap*2
 local left={x=r.x,y=r.y,w=lw,h=r.h};local mid={x=r.x+lw+gap,y=r.y,w=mw,h=r.h};local rt={x=mid.x+mw+gap,y=r.y,w=rw,h=r.h}
 ---------------- Left: world status (date, time, day, weather).
 local wh=math.floor(left.h*.56)
 local wr={x=left.x,y=left.y,w=left.w,h=wh}
 local y=panel(ui,wr,T('DangerWorld','WORLD STATUS'),P.accent,'Calendar')
 local clock=string.format('%02d:%02d',d.hour or 0,d.minute or 0)
 local s=line(ui,clock,wr.x+14,y,wr.w-28,P.text,UIFont.Large);y=y+lh(UIFont.Large)*s+2
 line(ui,W.DateText(d),wr.x+14,y,wr.w-28,P.accent,UIFont.Medium);y=y+lh(UIFont.Medium)+6
 line(ui,string.format(T('DangerDay','DAY %d'),d.day),wr.x+14,y,wr.w-28,amber,UIFont.Medium);y=y+lh(UIFont.Medium)+10
 local wicon,wtext=W.Weather(d)
 local bob=anim and math.sin(t*1.6)*2 or 0
 glyph(ui,wicon,wr.x+14,y+bob,42,P.accent)
 line(ui,wtext,wr.x+66,y+2,wr.w-80,P.text,UIFont.Medium)
 if d.temperature then line(ui,string.format('%.1f C',d.temperature),wr.x+66,y+4+lh(UIFont.Medium),wr.w-80,P.muted) end
 -- v0.10.51: the next rows start below the temperature line at any text size.
 y=y+math.max(52,6+lh(UIFont.Medium)+lh()+12)
 local rows={}
 if d.wind then rows[#rows+1]={'Wind',T('DangerWind','Wind'),string.format('%d km/h',math.floor(d.wind+.5))} end
 if d.rain then rows[#rows+1]={'Rain',T('DangerRain','Rain'),math.floor(d.rain*100+.5)..'%'} end
 rows[#rows+1]={'Survived',T('DangerAge','World age'),string.format(T('DangerDays','%d days'),d.worldDays)}
 rows[#rows+1]={'Kills',T('HomeKills','Zombies killed'),tostring(d.kills)}
 local rh=math.max(20,lh()+6)
 for _,row in ipairs(rows) do
  if y+rh>wr.y+wr.h-6 then break end
  ui:drawRect(wr.x+12,y,wr.w-24,rh,.35,P.row[1],P.row[2],P.row[3])
  glyph(ui,row[1],wr.x+15,y+2,rh-4,P.accent)
  line(ui,row[2],wr.x+rh+18,y+(rh-lh())/2,wr.w*.5,P.muted)
  right(ui,row[3],wr.x+wr.w-18,y+(rh-lh())/2,wr.w*.4,P.text)
  y=y+rh+3
 end
 ---------------- Left bottom: horde status.
 local hr={x=left.x,y=wr.y+wr.h+gap,w=left.w,h=left.h-wh-gap}
 local hc=hot and red or d.phase=='cooldown' and amber or d.phase=='ready' and P.phosphor or P.muted
 y=panel(ui,hr,T('DangerHorde','HORDE'),hc,'Horde')
 local pulse=hot and anim and (.6+.4*math.sin(t*7)) or 1
 local label=d.phaseLabel or (hot and T('HUDActive','ACTIVE') or d.phase=='sync' and T('HUDSync','Synchronizing...') or '')
 line(ui,label,hr.x+14,y,hr.w-28,{hc[1]*pulse,hc[2]*pulse,hc[3]*pulse},UIFont.Medium);y=y+lh(UIFont.Medium)+6
 if hot then
  line(ui,string.format('%s  %d / %d',T('HUDSpawned','Spawned'),d.spawned or 0,d.total or 0),hr.x+14,y,hr.w-28,P.text);y=y+lh()+6
  bar(ui,hr.x+14,y,hr.w-28,8,(d.spawned or 0)/math.max(1,d.total or 1),red);y=y+16
 else bar(ui,hr.x+14,y,hr.w-28,8,d.phaseProgress or 0,hc);y=y+16 end
 if d.phase=='ready' then line(ui,T('HUDReady','On alert: a horde may arrive'),hr.x+14,y,hr.w-28,P.muted);y=y+lh()+6 end
 if d.phase=='active' or d.phase=='cooldown' then
  glyph(ui,'Timer',hr.x+14,y,lh()+4,P.muted);line(ui,tostring(d.remaining),hr.x+22+lh(),y+2,hr.w-40,P.text);y=y+lh()+8
 end
 if y+lh()<hr.y+hr.h-6 then
  line(ui,string.format('%s x%s',T('DangerRaidSize','Horde size'),fmt(d.stats[d.stage].raid)),hr.x+14,y,hr.w-28,P.muted)
 end
 ---------------- Middle: stage gauge.
 local gr={x=mid.x,y=mid.y,w=mid.w,h=math.floor(mid.h*.60)}
 PDA.Panel(ui,gr.x,gr.y,gr.w,gr.h,col)
 line(ui,T('DangerTitle','WORLD DANGER'),gr.x+14,gr.y+10,gr.w-28,col)
 local cx,cy=gr.x+gr.w/2,gr.y+gr.h*.47;local R=math.max(46,math.min(gr.w*.30,gr.h*.33))
 -- Radar sweep behind the gauge; faster with the stage.
 local ring=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_PDA_Ring.png')
 if ring then
  for i=0,2 do
   local k=anim and ((t*(.25+.12*d.stage)+i/3)%1) or (i+1)/4;local rr=R*(.3+1.1*k)
   ui:drawTextureScaled(ring,cx-rr,cy-rr,rr*2,rr*2,.30*(1-k),col[1],col[2],col[3])
  end
 end
 if anim then
  local a=t*(.8+.25*d.stage)
  for k=0,14 do local aa=a-k*.05;ui:drawRect(cx+math.cos(aa)*R*.85,cy+math.sin(aa)*R*.85,3,3,.5*(1-k/14),col[1],col[2],col[3]) end
 end
 -- Five segments around the top of the dial.
 local a0,a1=math.pi*.80,math.pi*2.20;local seg=(a1-a0)/5
 for i=1,5 do
  local c=W.STAGE[i];local on=d.enabled and i<=d.stage
  arc(ui,cx,cy,R,a0+(i-1)*seg+.03,a0+i*seg-.03,on and 9 or 6,on and c or {.18,.22,.20},on and 1 or .8)
  local la=a0+(i-.5)*seg
  centre(ui,tostring(i),cx+math.cos(la)*(R+20),cy+math.sin(la)*(R+20)-lh()/2,20,on and c or P.muted)
 end
 -- Progress inside the current stage (inner arc) and the needle.
 if d.enabled then
  local p0=a0+(d.stage-1)*seg;local p1=p0+seg*(d.stage>=5 and 1 or d.progress)
  arc(ui,cx,cy,R-16,p0,p1,4,sc,.9)
  local na=p1;local nx,ny=cx+math.cos(na)*(R-6),cy+math.sin(na)*(R-6)
  for k=0,10 do local f=k/10;ui:drawRect(cx+(nx-cx)*f-2,cy+(ny-cy)*f-2,4,4,.9,P.text[1],P.text[2],P.text[3]) end
 end
 ui:drawRect(cx-6,cy-6,12,12,1,col[1],col[2],col[3])
 local big=d.enabled and tostring(d.stage) or '-'
 local beat=anim and d.enabled and (1+.05*math.sin(t*(2+d.stage))) or 1
 centre(ui,big,cx,cy-R*.62,R,col,UIFont.Large)
 local name=d.enabled and WD('Stage'..d.stage,'STAGE '..d.stage) or WD('Disabled','Disabled in sandbox settings')
 centre(ui,name,cx,cy+R*.78,gr.w-40,{col[1]*beat,col[2]*beat,col[3]*beat},UIFont.Medium)
 -- v0.10.92: the danger difficulty under the stage name.
 if d.enabled then
  local dn=math.max(1,math.min(6,tonumber(d.difficulty) or 2))
  local dc=({W.STAGE[1],P.muted,W.STAGE[3],W.STAGE[4],W.STAGE[5],P.accent})[dn]   -- v0.10.93: 6 Custom
  local key=(Danger.DIFFICULTY_NAMES or {})[dn] or 'DangerNormal'
  centre(ui,T('DangerDifficulty','Difficulty')..': '..T(key,key),cx,cy+R*.78+lh(UIFont.Medium)+6,gr.w-40,dc)
  -- v0.10.94: who rules the zombies (danger or the game's own values)
  local ry=cy+R*.78+lh(UIFont.Medium)+lh()+10
  if ry+lh()<gr.y+gr.h-34-lh() then centre(ui,d.rules and T('DangerZombieRulesOn','Zombies: danger rules') or T('DangerGameRules','Zombies: game rules'),cx,ry,gr.w-40,d.rules and P.text or P.muted) end
 end
 local cd
 if not d.enabled then cd=WD('DisabledHint','Enable World Danger to show live stats.')
 elseif d.forced then cd=T('DangerForced','Stage set by the server admin')
 elseif d.stage>=5 then cd=WD('Maximum','Maximum danger level reached')
 else cd=string.format(T('DangerNext','Next stage in %dd %dh'),d.daysLeft,d.hoursLeft) end
 centre(ui,cd,cx,gr.y+gr.h-30-lh(),gr.w-40,P.text)
 if d.enabled then bar(ui,gr.x+30,gr.y+gr.h-24,gr.w-60,8,d.progress,sc) end
 ---------------- Middle bottom: zombie population of the stage.
 local zr={x=mid.x,y=gr.y+gr.h+gap,w=mid.w,h=mid.h-gr.h-gap}
 y=panel(ui,zr,T('DangerPopulation','ZOMBIE POPULATION'),col,'ZHealth')
 local st=d.stats[d.stage]
 local tiles={{'Walk',WD('Slow','Slow'),fmt(st.slow)..'%',st.slow/100,P.phosphor},{'Run',WD('Fast','Fast'),fmt(st.fast)..'%',st.fast/100,amber},
  {'Sprint',WD('Sprint','Sprint'),fmt(st.sprint)..'%',st.sprint/100,red},{'ZHealth',WD('Health','Zombie health'),fmt(st.health*100)..'%',clamp(st.health/3,0,1),col},
  {'Horde',WD('Raid','Raid size'),'x'..fmt(st.raid),clamp(st.raid/4,0,1),col}}
 if not d.speedOn then local wv=T('DangerWorldOwn','World');for i=1,3 do tiles[i][3]=wv;tiles[i][4]=0 end end   -- 1.0.7b
 -- v0.10.94: a second row while the danger rules the zombies (amount, damage, infection, senses).
 local zv=d.rules and d.zr[d.stage] or nil;local rows={tiles}
 if zv then
  local sense=({T('DangerSense1','Sharp'),T('DangerSense2','Normal'),T('DangerSense3','Poor')})[math.max(1,math.min(3,zv.sight or 2))]
  rows[2]={{'Kills',T('DangerTile_Amount','Amount'),'x'..fmt(zv.popFactor or zv.pop),clamp((zv.popFactor or zv.pop)/2.75,0,1),col},{'Pain',T('DangerTile_Damage','Damage'),fmt(zv.dmg*100)..'%',clamp(zv.dmg/2,0,1),red},
   {'Sickness',T('DangerTile_Bite','Bite infection'),fmt(zv.bite)..'%',zv.bite/100,red},{'Discomfort',T('DangerTile_Scratch','Scratch infection'),fmt(zv.scratch)..'%',zv.scratch/100,amber},
   {'Radar',T('DangerTile_Senses','Senses'),sense,(4-(zv.sight or 2))/3,col}}
  if not d.infectionOn then local wv=T('DangerWorldOwn','World');for i=3,4 do rows[2][i][3]=wv;rows[2][i][4]=0 end end   -- 1.0.7b
 end
 local n=#tiles;local tw=math.floor((zr.w-28-(n-1)*8)/n);local all=zr.y+zr.h-12-y
 local th=#rows>1 and math.floor((all-8)/2) or all
 if #rows>1 and th<lh(UIFont.Large)+lh()+40 then rows={tiles};th=all end   -- too short for two rows
 for r,list in ipairs(rows) do
 local ry0=y+(r-1)*(th+8)
 for i,tl in ipairs(list) do
  local x=zr.x+14+(i-1)*(tw+8);local y=ry0
  ui:drawRect(x,y,tw,th,.55,P.row[1],P.row[2],P.row[3]);ui:drawRectBorder(x,y,tw,th,.5,P.edge[1],P.edge[2],P.edge[3])
  -- v0.10.92: icon, value and label as one block centred in the card, bigger than before.
  local lf=width(tl[2],UIFont.Medium)<=tw-12 and UIFont.Medium or UIFont.Small
  local vh,nh=lh(UIFont.Large),lh(lf)
  local is=math.floor(math.max(16,math.min(64,tw*.42,(th-24-vh-nh)*.8)))
  local bh=is+8+vh+6+nh;local by=y+math.max(6,math.floor((th-10-bh)/2))
  local wob=anim and i<=3 and math.sin(t*(2+i)+i)*2 or 0
  glyph(ui,tl[1],x+(tw-is)/2+wob,by,is,tl[5])
  centre(ui,tl[3],x+tw/2,by+is+8,tw-8,P.text,width(tl[3],UIFont.Large)<=tw-12 and UIFont.Large or UIFont.Medium)
  centre(ui,tl[2],x+tw/2,by+is+14+vh,tw-8,P.muted,lf)
  bar(ui,x+6,y+th-10,tw-12,4,tl[4],tl[5])
 end
 end
 -- Stacked speed bar under the tiles' title.
 ---------------- Right: stage timeline.
 y=panel(ui,rt,T('DangerTimeline','STAGE TIMELINE'),P.accent,'Radar')
 local rowH=math.floor((rt.y+rt.h-10-y)/5)
 for s=1,5 do
  local yy=y+(s-1)*rowH;local c=W.STAGE[s];local cur=d.enabled and s==d.stage;local past=d.enabled and s<d.stage
  local a=cur and 1 or past and .55 or .75
  ui:drawRect(rt.x+12,yy+2,rt.w-24,rowH-6,cur and .9 or .45,cur and P.buttonHover[1] or P.row[1],cur and P.buttonHover[2] or P.row[2],cur and P.buttonHover[3] or P.row[3])
  ui:drawRect(rt.x+12,yy+2,4,rowH-6,1,c[1],c[2],c[3])
  if cur then local k=anim and (.5+.5*math.sin(t*4)) or 1;ui:drawRectBorder(rt.x+12,yy+2,rt.w-24,rowH-6,k,c[1],c[2],c[3]) end
  -- v0.10.78: the NOW / PASSED tag always has its own line under the stage title (never over it, whatever the language or font).
  local title=WD('Stage'..s,'STAGE '..s);local tfont=cur and UIFont.Medium or UIFont.Small
  local tag=cur and T('DangerNow','NOW') or past and T('DangerPassed','PASSED') or nil;local tagW=tag and width(tag) or 0
  local tagY=tag and yy+10+lh(tfont) or yy+8
  line(ui,title,rt.x+24,yy+8,tagY>yy+8 and rt.w-48 or rt.w-48-tagW-12,cur and c or past and P.muted or P.text,tfont,a)
  local ss=d.stats[s]
  -- Speeds on one line, zombie health and horde size on the next (when they fit).
  local lines={{{'Walk',fmt(ss.slow)..'%'},{'Run',fmt(ss.fast)..'%'},{'Sprint',fmt(ss.sprint)..'%'}},{{'ZHealth',fmt(ss.health*100)..'%'},{'Horde','x'..fmt(ss.raid)}}}
  if not d.speedOn then for i=1,3 do lines[1][i][2]=T('DangerWorldOwn','World') end end   -- 1.0.7b
  local two=rowH>=lh(UIFont.Medium)+2*lh()+26
  -- v0.10.94: amount, damage and bite infection on a third line (when the danger rules the zombies and it fits)
  local zs=d.rules and d.zr[s] or nil
  if zs and rowH>=lh(UIFont.Medium)+3*lh()+34 then lines[3]={{'Kills','x'..fmt(zs.popFactor or zs.pop)},{'Pain',fmt(zs.dmg*100)..'%'},{'Sickness',d.infectionOn and fmt(zs.bite)..'%' or T('DangerWorldOwn','World')}} end
  local pw=(rt.w-48)/3
  for li,parts in ipairs(lines) do
   local iy=two and (yy+rowH-10-(#lines+1-li)*(lh()+4)) or (yy+rowH-10-lh())
   if (two or li==1) and iy>math.max(yy+8+lh(),tagY>yy+8 and tagY+lh()+2 or 0) then
    for i,pt in ipairs(two and parts or {lines[1][3],lines[2][1],lines[2][2]}) do
     local px=rt.x+24+(i-1)*pw;glyph(ui,pt[1],px,iy,lh(),P.muted,a)
     line(ui,pt[2],px+lh()+4,iy,pw-lh()-8,P.text,UIFont.Small,a)
    end
   end
  end
  if tag then line(ui,tag,rt.x+rt.w-24-tagW,tagY,tagW,cur and c or P.muted,UIFont.Small,cur and 1 or .8) end
 end
end
return W
