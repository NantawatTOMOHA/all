local Words=require 'PRPGE_Words'   -- 1.0.1: Chinese line breaks
-- v0.10.48: 360 turn, heart pump, Operations page, text size, vitals without failing calls.
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
-- v0.10.47: health/endurance gauges, heart monitor, vital icons.
-- v0.10.46: class rank tabs, survivor facts with icons, one bar format for vitals.
-- v0.10.45: PDA "Home" tab. A read-only overview of the survivor: live 3D model,
-- identity, RPG archetype derived from the owned nodes, class affinity, level and
-- progress, vital signs, condition, best skills and world state. Presentation only.
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local L=require 'PRPGE_Localization'
local R=require 'PRPGE_CircularReflow'
local Model=require 'PRPGE_EffectsModel'
local A=require 'PRPGE_AscensionCore'
local Levels=require 'RPG_Client_LevelTable'
local Portrait=require 'PRPGE_Portrait'
local Frames=require 'PRPGE_RankFrames'
local H={}
local P=PDA.P;local C=Model.COLORS
local amber={1,.70,.26};local gold={1,.83,.40};local red={1,.36,.30}
local function clamp(v,a,b) return math.max(a,math.min(b,v)) end
local function now() return (getTimestampMs and getTimestampMs() or 0)/1000 end
local function tm() return getTextManager() end
local function ts() return PDA.TextScale and PDA.TextScale() or 1 end
local function width(s,font) return tm():MeasureStringX(font or UIFont.Small,tostring(s))*ts() end
local function lh(font) return tm():MeasureStringY(font or UIFont.Small,'Ag')*ts() end
local function T(key,fallback)
 local ok,s=pcall(getText,'UI_PRPGE_'..key);if ok and type(s)=='string' and s~='UI_PRPGE_'..key then return s end;return fallback
end
local function safe(f,default) local ok,v=pcall(f);if ok and v~=nil then return v end;return default end
-- Survivor PDA 1.0.4: which features are on (a feature switched off shows nothing of itself here)
local function access() local ok,A=pcall(require,'PRPGE_PDAAccess');return ok and type(A)=='table' and A or nil end
function H.TreeOn() local A=access();return not (A and A.Removed and A.Removed('tree')) end
function H.PrestigeOn()
 if not H.TreeOn() then return false end
 local ok,S=pcall(require,'PRPGE_Settings');return not (ok and type(S)=='table' and S.Get and S.Get('PrestigeEnabled')==false)
end
H.TREE_FACTS={Level=true,XP=true,SP=true,Nodes=true,Archetype=true,Prestige=true,Reset=true}
-- Text shrunk to fit one line.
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
local function wrapLines(s,maxW,font)
 local out,cur={}, ''
 local ws,js=Words.Split(s)
 for i,word in ipairs(ws) do
  local cand=cur=='' and word or cur..js[i]
  if cur~='' and width(cand,font)>maxW then out[#out+1]=cur;cur=word else cur=cand end
 end
 if cur~='' then out[#out+1]=cur end
 return out
end
local function panel(ui,r,title,accent)
 PDA.Panel(ui,r.x,r.y,r.w,r.h,accent)
 if title then
  line(ui,title,r.x+14,r.y+10,r.w-28,accent or P.accent,UIFont.Small)
  ui:drawRect(r.x+14,r.y+10+lh()+4,r.w-28,1,.5,P.edge[1],P.edge[2],P.edge[3])
 end
 return r.y+10+lh()+12
end
local function bar(ui,x,y,w,h,frac,c,bg)
 local b=bg or {.03,.07,.05}
 ui:drawRect(x,y,w,h,1,b[1],b[2],b[3])
 ui:drawRect(x,y,w*clamp(frac,0,1),h,1,c[1],c[2],c[3])
 for i=1,9 do ui:drawRect(x+w*i/10,y,1,h,.30,0,0,0) end
end
----------------------------------------------------------------------------
-- Data.
----------------------------------------------------------------------------
-- Class affinity from owned nodes: class nodes count 1 for their class; shared
-- ring, hybrid and specialty nodes count half for each class of their pair.
function H.Affinity(nodes)
 local score={};for _,c in ipairs(Model.ORDER) do score[c]=0 end
 for id,on in pairs(nodes or {}) do
  local n=on==true and R.NODES[id]
  if n then
   if n.kind=='class' and score[n.track] then score[n.track]=score[n.track]+1
   elseif n.kind=='ring' then
    for _,side in ipairs(Model.RingSides(id) or {}) do if score[side.code] then score[side.code]=score[side.code]+.5 end end
   elseif n.kind=='hybrid' and R.HYBRIDS[n.track] then   -- v0.10.80: specialty nodes give no class affinity
    local pair=R.HYBRIDS[n.track];score[pair.a]=score[pair.a]+.5;score[pair.b]=score[pair.b]+.5
   end
  end
 end
 return score
end
-- Archetype: specialist, the hybrid of the two leading classes, or versatile.
-- v0.10.78: traders on the Dossier. The main trader is the unlocked trader you are closest to
-- (highest relationship; ties keep the SURVIVOR.NET order).
local libs
function H.TraderLibs()
 if libs==nil then
  local ok1,TC=pcall(require,'PRPGE_TradersClient');local ok2,TD=pcall(require,'PRPGE_TradersData');local ok3,V=pcall(require,'PRPGE_PDATraders')
  libs=(ok1 and ok2 and type(TC)=='table' and type(TD)=='table') and {TC=TC,TD=TD,V=ok3 and type(V)=='table' and V or nil} or false
 end
 return libs or nil
end
function H.TradersShown()
 local lb=H.TraderLibs();if not lb then return false end
 local ok,A=pcall(require,'PRPGE_PDAAccess')
 if ok and type(A)=='table' and A.Removed and A.Removed('traders') then return false end
 return true
end
function H.MainTrader()
 local lb=H.TraderLibs();if not lb or not lb.TC.state then return nil end
 local best,be
 for _,id in ipairs(lb.TD.ORDER) do
  local e=lb.TC.Trader(id);local t=lb.TD.Get(id)
  if e and e.unlocked and t and t.active and (not be or (e.rep or 0)>(be.rep or 0)) then best,be=id,e end
 end
 return best,be
end
-- v0.10.78: the steps of a class for its affinity bar: left hybrid (shared with the previous class),
-- the 12 class nodes, right hybrid (shared with the next class). Hybrid nodes count on both bars.
local function has(nodes,id) return nodes and nodes[id]==true end
local function blend(a,b) return {(a[1]+b[1])/2,(a[2]+b[2])/2,(a[3]+b[3])/2} end
function H.ClassSteps(code,nodes)
 local out={class={},have=0,total=12}
 for i=1,12 do out.class[i]=has(nodes,string.format('PRPGE_%s_%02d',code,i));if out.class[i] then out.have=out.have+1 end end
 for hc,pair in pairs(R.HYBRIDS or {}) do
  local side=pair.b==code and 'left' or pair.a==code and 'right' or nil
  if side then
   local h={code=hc,color=blend(C[pair.a] or P.accent,C[pair.b] or P.accent),owned={}}
   for i=1,6 do h.owned[i]=has(nodes,string.format('PRPGE_%s_HY_%02d',hc,i));if h.owned[i] then out.have=out.have+1 end end
   out[side]=h;out.total=out.total+6
  end
 end
 return out
end
function H.MainTraderFact()
 local lb=H.TraderLibs();local id,e=H.MainTrader()
 if not id then return {'Trader',T('HomeMainTrader','Trader'),T('HomeNoMainTrader','None yet'),P.muted} end
 return {'Trader',T('HomeMainTrader','Trader'),lb.TD.Get(id).name,C[id] or P.accent,trader=id}
end
-- v0.10.78: traders on the Dossier. The main trader is the unlocked trader you are closest to
-- (highest relationship; ties keep the SURVIVOR.NET order).
local libs
function H.TraderLibs()
 if libs==nil then
  local ok1,TC=pcall(require,'PRPGE_TradersClient');local ok2,TD=pcall(require,'PRPGE_TradersData');local ok3,V=pcall(require,'PRPGE_PDATraders')
  libs=(ok1 and ok2 and type(TC)=='table' and type(TD)=='table') and {TC=TC,TD=TD,V=ok3 and type(V)=='table' and V or nil} or false
 end
 return libs or nil
end
function H.TradersShown()
 local lb=H.TraderLibs();if not lb then return false end
 local ok,A=pcall(require,'PRPGE_PDAAccess')
 if ok and type(A)=='table' and A.Removed and A.Removed('traders') then return false end
 return true
end
function H.MainTrader()
 local lb=H.TraderLibs();if not lb or not lb.TC.state then return nil end
 local best,be
 for _,id in ipairs(lb.TD.ORDER) do
  local e=lb.TC.Trader(id);local t=lb.TD.Get(id)
  if e and e.unlocked and t and t.active and (not be or (e.rep or 0)>(be.rep or 0)) then best,be=id,e end
 end
 return best,be
end
function H.MainTraderFact()
 local lb=H.TraderLibs();local id,e=H.MainTrader()
 if not id then return {'Trader',T('HomeMainTrader','Trader'),T('HomeNoMainTrader','None yet'),P.muted} end
 return {'Trader',T('HomeMainTrader','Trader'),lb.TD.Get(id).name,C[id] or P.accent,trader=id}
end
-- v0.10.80: the nodes that give a class affinity - its 12 class nodes, the 12 mixed ring nodes it shares
-- with its neighbours and the 12 hybrid nodes of its two hybrids (specialties do not count): 36 for every
-- class, the same nodes H.Affinity scores. A shared node counts for both of its classes; full = all 36.
function H.AffinityNodes(nodes)
 local out={};for _,c in ipairs(Model.ORDER) do out[c]={own=0,total=0} end
 local function add(c,on) local e=out[c];if e then e.total=e.total+1;if on then e.own=e.own+1 end end end
 for id,n in pairs(R.NODES or {}) do
  local on=nodes and nodes[id]==true
  if n.kind=='class' then add(n.track,on)
  elseif n.kind=='ring' then for _,side in ipairs(Model.RingSides(id) or {}) do add(side.code,on) end
  elseif n.kind=='hybrid' and R.HYBRIDS and R.HYBRIDS[n.track] then local pair=R.HYBRIDS[n.track];add(pair.a,on);add(pair.b,on) end
 end
 return out
end
function H.Archetype(nodes)
 local score=H.Affinity(nodes);local order={}
 for _,c in ipairs(Model.ORDER) do order[#order+1]=c end
 table.sort(order,function(a,b) return score[a]>score[b] or score[a]==score[b] and a<b end)
 local a,b=order[1],order[2];local total=0;for _,c in ipairs(Model.ORDER) do total=total+score[c] end
 -- v0.10.100: no class nodes (after a prestige): the name of the prestige profession
 if score[a]<=0 then
  local best;for id,on in pairs(nodes or {}) do if on==true then local x,y=tostring(id):match('^PRPGE_PP_(%u%u)_(%u%u)_%d%d$');if x and (not best or x..'_'..y<best) then best=x..'_'..y end end end
  if best then return {kind='prestige',code=best,title=L.Class(best),text=T('Blurb_PP_'..best,''),color=gold,classes={},score=score} end
 end
 if score[a]<=0 then return {kind='none',title=T('HomeNoClass','UNSPECIALISED SURVIVOR'),text=T('Blurb_None','Every path is still open. Spend skill points to shape who this survivor becomes.'),color=P.accent,score=score} end
 if score[b]>=score[a]*.6 then
  for code,pair in pairs(R.HYBRIDS) do
   if (pair.a==a and pair.b==b) or (pair.a==b and pair.b==a) then
    return {kind='hybrid',code=code,title=L.Class(code),text=T('Blurb_'..code,''),color=C[code] or C[a],classes={a,b},score=score}
   end
  end
  if score[order[3]]>=score[a]*.6 then
   return {kind='versatile',title=T('HomeVersatile','VERSATILE SURVIVOR'),text=T('Blurb_Versatile','A broad mix of disciplines: adaptable, never cornered, master of none yet.'),color=P.accent,classes={a,b,order[3]},score=score}
  end
 end
 return {kind='class',code=a,title=L.Class(a),text=T('Blurb_'..a,''),color=C[a],classes={a},score=score,total=total}
end
-- Vital signs. Every bar has the same meaning: its length is how much of the
-- named thing there is (more fatigue = longer bar, more health = longer bar);
-- only the colour says whether that is good or bad. Values are normalised with
-- each stat's own engine range (0-1 or 0-100 in Build 42).
local STATS={
 {'HUNGER','HomeHunger','Hunger',true},{'THIRST','HomeThirst','Thirst',true},{'FATIGUE','HomeFatigue','Fatigue',true},
 {'ENDURANCE','HomeEndurance','Endurance',false},{'STRESS','HomeStress','Stress',true},{'PANIC','HomePanic','Panic',true},
 {'PAIN','HomePain','Pain',true},{'BOREDOM','HomeBoredom','Boredom',true},{'UNHAPPINESS','HomeUnhappy','Unhappiness',true},
 {'SICKNESS','HomeSickness','Sickness',true},{'WETNESS','HomeWetness','Wetness',true},{'DISCOMFORT','HomeDiscomfort','Discomfort',true},
}
H.STATS=STATS
local ranges={}
local function normalised(stat,v)
 local r=ranges[stat]
 if r==nil then
  local function get(m) if type(stat)=='userdata' or type(stat)=='table' then local ok,f=pcall(function() return stat[m] end);if ok and f then local ok2,x=pcall(f,stat);if ok2 then return x end end end end
  r={get('getMinimumValue'),get('getMaximumValue')};ranges[stat]=r
 end
 local lo,hi=r[1],r[2]
 if type(lo)=='number' and type(hi)=='number' and hi>lo then return clamp((v-lo)/(hi-lo),0,1) end
 return clamp(v>1.5 and v/100 or v,0,1)
end
-- Sampled 4 times per second (the page draws every frame).
local vitalsCache,vitalsAt,vitalsFor=nil,-100,nil
local vitalsBroken={}
function H.Vitals(p)
 local t0=now()
 if vitalsCache and vitalsFor==p and t0-vitalsAt<.25 then return vitalsCache end
 vitalsCache=H.ReadVitals(p);vitalsAt=t0;vitalsFor=p
 return vitalsCache
end
function H.ReadVitals(p)
 local health=safe(function() return p:getBodyDamage():getOverallBodyHealth()/100 end,1)
 local out={health=clamp(health,0,1),stats={{label=T('HomeHealth','Health'),value=clamp(health,0,1),bad=false,key='HEALTH'}}}
 local st=safe(function() return p:getStats() end)
 for _,s in ipairs(STATS) do
  local stat=CharacterStat and CharacterStat[s[1]]
  local v=st and stat and safe(function() return st:get(stat) end)
  if type(v)=='number' then out.stats[#out.stats+1]={label=T(s[2],s[3]),value=normalised(stat,v),bad=s[4],key=s[1]} end
 end
 local bd=safe(function() return p:getBodyDamage() end)
 -- v0.10.48: only methods that exist are called (missing ones are never tried).
 local function has(o,m) return o~=nil and safe(function() return o[m]~=nil end,false)==true end
 local function call(o,m)
  if vitalsBroken[m] or not has(o,m) then return nil end
  local ok,v=pcall(function() return o[m](o) end)
  if not ok then vitalsBroken[m]=true;return nil end -- never retried
  return v
 end
 local function count(m) return call(bd,m) end
 out.bleeding=count('getNumPartsBleeding') or 0
 out.scratched=count('getNumPartsScratched') or 0
 out.bitten=count('getNumPartsBitten') or 0
 -- Deep wounds and fractures counted over the body parts (B42 has no totals).
 local parts=call(bd,'getBodyParts')
 if parts and has(parts,'size') then
  local deep,frac=0,0
  for i=0,(call(parts,'size') or 0)-1 do
   local bp=safe(function() return parts:get(i) end)
   if bp then
    if call(bp,'deepWounded')==true or call(bp,'isDeepWounded')==true then deep=deep+1 end
    local ft=call(bp,'getFractureTime');if type(ft)=='number' and ft>0 then frac=frac+1 end
   end
  end
  out.deep,out.fractures=deep,frac
 end
 out.temperature=call(bd,'getTemperature') or call(p,'getTemperature')
 local inf=call(bd,'IsInfected');if inf==nil then inf=call(bd,'isInfected') end
 if type(inf)=='boolean' then out.infected=inf end
 out.weight=safe(function() return p:getInventoryWeight() end,0);out.maxWeight=safe(function() return p:getMaxWeight() end,0)
 out.kills=safe(function() return p:getZombieKills() end,0);out.survived=safe(function() return p:getTimeSurvived() end,'')
 return out
end
-- Colour of a bar: the PDA colour when fine (v0.10.49: follows the danger
-- theme like the rest of the screen), amber, then red.
function H.VitalColor(s)
 local level=s.bad and s.value or 1-s.value
 return level<.30 and P.phosphor or level<.60 and amber or red
end
----------------------------------------------------------------------------
-- Class rank: the highest milestone reached on each path. A class counts at
-- Proficiency (node VI) or Mastery (node XII); a hybrid Mastery replaces both of
-- its classes; a prestige profession replaces both of its hybrids. Several
-- paths at their own top are shown as rotating tabs.
----------------------------------------------------------------------------
H.TIER={PROFICIENCY=1,MASTERY=2,HYBRID=3,PRESTIGE=4}
local function owns(nodes,id) return nodes and nodes[id]==true end
local function mix(a,b) return {(a[1]+b[1])/2,(a[2]+b[2])/2,(a[3]+b[3])/2} end
function H.Ranks(nodes)
 local list,byCode={}, {}
 for _,c in ipairs(Model.ORDER) do
  local tier=owns(nodes,'PRPGE_'..c..'_12') and 2 or owns(nodes,'PRPGE_'..c..'_06') and 1 or nil
  if tier then
   local e={code=c,tier=tier,node='PRPGE_'..c..(tier==2 and '_12' or '_06'),title=L.Class(c),color=C[c],classes={c}}
   local have=0;for i=1,12 do if owns(nodes,string.format('PRPGE_%s_%02d',c,i)) then have=have+1 end end
   e.have,e.total=have,12;byCode[c]=e;list[#list+1]=e
  end
 end
 local hybrids={}
 for code,pair in pairs(R.HYBRIDS or {}) do
  if owns(nodes,'PRPGE_'..code..'_HY_06') then
   local e={code=code,tier=3,node='PRPGE_'..code..'_HY_06',title=L.Class(code),color=mix(C[pair.a] or P.accent,C[pair.b] or P.accent),classes={pair.a,pair.b}}
   local have=0;for i=1,6 do if owns(nodes,string.format('PRPGE_%s_HY_%02d',code,i)) then have=have+1 end end
   e.have,e.total=have,6;hybrids[code]=e
  end
 end
 -- Prestige professions: PRPGE_PP_<A>_<B>_0n, A and B are hybrids.
 local prestige={}
 for id,on in pairs(nodes or {}) do
  local a,b,n
  if on==true then a,b,n=tostring(id):match('^PRPGE_PP_(%u%u)_(%u%u)_(%d%d)$') end
  if a then
   local track=a..'_'..b;local stage=tonumber(n)
   local e=prestige[track]
   if not e then
    e={code=track,tier=4,stage=0,title=L.Class(track),color=gold,classes={},hybrids={a,b},have=0,total=1};prestige[track]=e   -- v0.10.97: one node each
   end
   e.have=e.have+1
   if stage>e.stage then e.stage=stage;e.node=id end
  end
 end
 -- v0.10.97: the prestige rank is how many professions you have (one is PRESTIGE I), not the old node stage
 local ranks=0;for _ in pairs(prestige) do ranks=ranks+1 end;for _,e in pairs(prestige) do e.rank=ranks;e.have=math.min(e.have,1) end
 local removed={}
 for _,e in pairs(prestige) do for _,h in ipairs(e.hybrids) do removed['H'..h]=true end end
 for code,e in pairs(hybrids) do
  if not removed['H'..code] then list[#list+1]=e;for _,c in ipairs(e.classes) do removed[c]=true end end
 end
 for _,e in pairs(prestige) do
  list[#list+1]=e
  for _,h in ipairs(e.hybrids) do local pair=R.HYBRIDS and R.HYBRIDS[h];if pair then removed[pair.a]=true;removed[pair.b]=true end end
 end
 local out={}
 for _,e in ipairs(list) do if not (e.tier<=2 and removed[e.code]) then out[#out+1]=e end end
 table.sort(out,function(x,y) if x.tier~=y.tier then return x.tier>y.tier end;if (x.have or 0)~=(y.have or 0) then return (x.have or 0)>(y.have or 0) end;return x.code<y.code end)
 return out
end
function H.TierName(e)
 if e.tier==1 then return L.Get('Proficiency') elseif e.tier==2 then return L.Get('Mastery')
 elseif e.tier==3 then return T('RankHybridMastery','HYBRID MASTERY') end
 local roman={'I','II','III','IV','V','VI','VII','VIII'}
 return L.Get('Prestige')..' '..(roman[e.rank or 1] or tostring(e.rank))
end
function H.NextStep(e)
 if e.tier==1 then return string.format(T('RankNextMastery','Next: Mastery - %d/12 class nodes'),e.have or 0)
 elseif e.tier==2 then return T('RankNextHybrid','Next: a hybrid Mastery with a neighbouring class')
 elseif e.tier==3 then return T('RankNextPrestige','Next: a prestige profession')
 end   -- v0.10.97: a prestige profession is a single node: its path is complete
 return T('RankTop','Highest rank of this path reached')
end
-- Rotating tab: picked by the player, otherwise every 6 seconds.
-- v0.10.51: automatic rotation every H.ROTATE seconds through the reached ranks,
-- paused while the mouse is over the panel; the arrows step and restart the timer.
H.ROTATE=5
function H.RankIndex(ui,n)
 local a=ui._rankAuto;if not a then a={i=1,at=now()};ui._rankAuto=a end
 -- Old callers/tests may still pick through _rankPick.
 if ui._rankPick then a.i=ui._rankPick.i or a.i;a.at=now();ui._rankPick=nil end
 if n<1 then a.i=1;ui._rankIndex=1;return 1 end
 a.i=PRPGE_Wrap(a.i,n)
 local r=ui._rankRect;local over=false
 if r and getMouseX then
  local mx,my=getMouseX()-ui:getAbsoluteX(),getMouseY()-ui:getAbsoluteY()
  over=mx>=r.x and my>=r.y and mx<r.x+r.w and my<r.y+r.h
 end
 a.over=over
 if n<=1 or over or (PDA.Pref and PDA.Pref('rankrotate')==0) then a.at=now()
 elseif now()-a.at>=H.ROTATE then a.i=PRPGE_Wrap(a.i+1,n);a.at=now() end
 ui._rankIndex=a.i
 return a.i
end
function H.RankStep(ui,dir)
 local n=math.max(1,ui._rankCount or 1);local a=ui._rankAuto or {i=1}
 a.i=PRPGE_Wrap((ui._rankIndex or a.i or 1)+dir,n);a.at=now();ui._rankAuto=a;ui._rankIndex=a.i
 return a.i
end
function H.Identity(p)
 local d=safe(function() return p:getDescriptor() end)
 local name=d and (safe(function() return d:getForename() end,'')..' '..safe(function() return d:getSurname() end,'')) or ''
 local prof=''
 if d and CharacterProfessionDefinition then
  prof=safe(function() return CharacterProfessionDefinition.getCharacterProfessionDefinition(d:getCharacterProfession()):getUIName() end,'')
 end
 return {name=name:gsub('^%s+',''):gsub('%s+$',''),profession=prof}
end
function H.TopSkills(p,count)
 local list={}
 if PerkFactory and PerkFactory.PerkList then
  safe(function()
   for i=0,PerkFactory.PerkList:size()-1 do
    local perk=PerkFactory.PerkList:get(i)
    if perk and perk:getParent()~=Perks.None then
     local lv=p:getPerkLevel(perk) or 0
     if lv>0 then list[#list+1]={name=perk:getName(),level=lv} end
    end
   end
  end)
 end
 table.sort(list,function(a,b) return a.level>b.level or a.level==b.level and a.name<b.name end)
 while #list>(count or 6) do table.remove(list) end
 return list
end
----------------------------------------------------------------------------
-- v0.10.47: heart monitor. The rate rises with panic, stress, exhaustion and
-- low health; the trace weakens when health is low or the survivor is worn
-- out, and becomes irregular in critical states.
----------------------------------------------------------------------------
-- 0 still, 1 walking, 2 running or sprinting.
function H.Motion()
 local p=getSpecificPlayer and getSpecificPlayer(0);if not p then return 0 end
 local function q(m) return p[m]~=nil and safe(function() return p[m](p) end,false)==true end
 if q('isSprinting') or q('isRunning') then return 2 end
 if q('isPlayerMoving') then return 1 end
 return 0
end
H.VITAL_ICON={HUNGER='Hunger',THIRST='Thirst',FATIGUE='Fatigue',STRESS='Stress',PANIC='Panic',PAIN='Pain',BOREDOM='Boredom',
 UNHAPPINESS='Unhappy',SICKNESS='Sickness',WETNESS='Wetness',DISCOMFORT='Discomfort',HEALTH='Heart',ENDURANCE='Endurance'}
local heartTex={}
local function icon_(ui,name,x,y,s,c,a)
 if heartTex[name]==nil then heartTex[name]=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_Info'..name..'.png') or false end
 if heartTex[name] then ui:drawTextureScaled(heartTex[name],x,y,s,s,a or 1,c[1],c[2],c[3]) end
end
local function stat(v,key,d) for _,s in ipairs(v.stats or {}) do if s.key==key then return s.value end end;return d or 0 end
local function hash(n) local x=math.sin(n*12.9898)*43758.5453;return x-math.floor(x) end
-- One beat: P wave, QRS spike, T wave (phase 0..1, value -0.4..1).
local function wave(p)
 if p<.10 then return 0 elseif p<.18 then return .12*math.sin((p-.10)/.08*math.pi)
 elseif p<.24 then return 0 elseif p<.26 then return -.15*(p-.24)/.02
 elseif p<.29 then return -.15+1.15*(p-.26)/.03 elseif p<.32 then return 1-1.35*(p-.29)/.03
 elseif p<.35 then return -.35+.35*(p-.32)/.03 elseif p<.48 then return 0
 elseif p<.64 then return .25*math.sin((p-.48)/.16*math.pi) end
 return 0
end
H.Wave=wave
function H.Heart(v)
 local hp=clamp(v.health or 1,0,1);local en=clamp(stat(v,'ENDURANCE',1),0,1);local fat=clamp(stat(v,'FATIGUE'),0,1)
 local panic=clamp(stat(v,'PANIC'),0,1);local stress=clamp(stat(v,'STRESS'),0,1)
 local bpm=62+70*panic+28*stress+35*(1-en)+18*fat+math.max(0,.5-hp)*90
 bpm=clamp(bpm,45,175)
 local amp=(.35+.65*hp)*(fat>.7 and (1-(fat-.7)*1.4) or 1)
 local irregular=hp<.30 or fat>.85
 local col=hp<.30 and red or (hp<.60 or fat>.70 or en<.25) and amber or P.phosphor
 local t=PDA.Animated() and now() or 1.234
 local beatLen=60/bpm;local ph=(t%beatLen)/beatLen
 local function bump(x,c,w) local d=math.abs(x-c);d=math.min(d,1-d);return math.exp(-(d/w)^2) end
 local kick=PDA.Animated() and (bump(ph,.30,.045)+.55*bump(ph,.46,.05))*(.55+.45*hp) or 0
 return {bpm=math.floor(bpm+.5),amp=amp,irregular=irregular,color=col,t=t,kick=kick}
end
function H.DrawECG(ui,r,h)
 ui:drawRect(r.x,r.y,r.w,r.h,.75,.004,.018,.012)
 for gx=r.x,r.x+r.w,12 do ui:drawRect(gx,r.y,1,r.h,.10,P.edge[1],P.edge[2],P.edge[3]) end
 for gy=r.y,r.y+r.h,10 do ui:drawRect(r.x,gy,r.w,1,.10,P.edge[1],P.edge[2],P.edge[3]) end
 local c=h.color;local speed=110;local beatW=speed*60/h.bpm
 local base=r.y+r.h*.66;local scale=r.h*.52*h.amp
 local label=h.bpm..' '..T('HomeBPM','BPM');local lw=width(label)+30
 local px,py
 local x0,x1=r.x+2,r.x+r.w-lw
 for x=x0,x1,2 do
  local wx=x-x0+h.t*speed;local k=math.floor(wx/beatW);local p=(wx-k*beatW)/beatW
  local a=1
  if h.irregular then
   -- Uneven beats: some weaker, some dropped.
   local hv=hash(k);if hv<.18 then a=0 else a=.55+.45*hv end
   p=clamp(p*(.85+.3*hash(k+7)),0,1)
  end
  local yy=base-wave(p)*scale*a+(h.irregular and (hash(x*3.1+h.t)-.5)*2 or 0)
  if px then
   local fade=.25+.75*(x-x0)/math.max(1,x1-x0)
   ui:drawLineRect(px,py,x,yy,c[1],c[2],c[3],fade);ui:drawLineRect(px,py+1,x,yy+1,c[1],c[2],c[3],fade*.6)
  end
  px,py=x,yy
 end
 -- Write head and the rate.
 if px then ui:drawRect(px-2,py-2,5,5,1,1,1,1) end
 icon_(ui,'Heart',r.x+r.w-lw+4,r.y+(r.h-18)/2,18*(1+.2*h.kick),c)
 line(ui,label,r.x+r.w-lw+26,r.y+(r.h-lh())/2,lw-28,c)
end
----------------------------------------------------------------------------
-- Live 3D survivor: a top-level vanilla UI3DModel kept above the PDA (a
-- panel's own render paints over its children, which hid it in v0.10.45).
----------------------------------------------------------------------------
-- v0.10.52: a list that does not fit its panel scrolls by rows (wheel over it).
function H.ListView(ui,id,items,area,y,rowH,bottom)
 ui._lists=ui._lists or {};ui._listScroll=ui._listScroll or {}
 local cap=math.max(1,math.floor((bottom-y)/math.max(1,rowH)))
 local maxOff=math.max(0,#items-cap)
 local off=clamp(ui._listScroll[id] or 0,0,maxOff);ui._listScroll[id]=off
 ui._lists[id]={x=area.x,y=area.y,w=area.w,h=area.h,max=maxOff}
 local out={};for i=off+1,math.min(#items,off+cap) do out[#out+1]=items[i] end
 if maxOff>0 then
  local trH=cap*rowH;local th=math.max(10,trH*cap/#items);local ty=y+(trH-th)*off/maxOff
  ui:drawRect(area.x+area.w-7,y,3,trH,.35,P.row[1],P.row[2],P.row[3])
  ui:drawRect(area.x+area.w-7,ty,3,th,.9,P.accent[1],P.accent[2],P.accent[3])
 end
 return out
end
function H.Wheel(ui,x,y,delta)
 for id,a in pairs(ui._lists or {}) do
  if a.max>0 and x>=a.x and y>=a.y and x<a.x+a.w and y<a.y+a.h then
   ui._listScroll[id]=clamp((ui._listScroll[id] or 0)+(delta>0 and 1 or -1),0,a.max);return true
  end
 end
 return false
end
function H.Model(ui,x,y,w,h,show)
 if not ui._homeModel then ui._homeModel=Portrait.New({rotate=true}) end
 local m=ui._homeModel;if not m then return nil end
 -- Only once the page is on screen: after the boot and the loading transition.
 -- v0.10.52: while the page is scrolled the model fits the visible part of its well.
 if ui._clipTop and (ui._pageMax or 0)>0 then
  local y0,y1=math.max(y,ui._clipTop),math.min(y+h,ui._clipBot)
  if y1-y0<60 then show=false else y,h=y0,y1-y0 end
 end
 if show==false or (PDA.ContentReady and not PDA.ContentReady(ui)) then Portrait.Hide(m) else Portrait.Place(m,ui,x,y,w,h) end
 return m
end
function H.Hide(ui) if ui._homeModel then Portrait.Hide(ui._homeModel) end end
function H.Destroy(ui) if ui._homeModel then Portrait.Destroy(ui._homeModel);ui._homeModel=nil end end
----------------------------------------------------------------------------
-- Rendering.
----------------------------------------------------------------------------
local icons={}
local function icon(name)
 if icons[name]==nil then icons[name]=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_Info'..name..'.png') or false end
 return icons[name] or nil
end
H.ICON=icon
-- Survivor facts: {icon, label, value, colour}; drawn while they fit.
function H.Facts(ui,p,st,v,arch)
 local level=math.max(1,math.floor(tonumber(st.level) or 1));local xp=math.max(0,tonumber(st.xp) or 0)
 local req=math.max(1,tonumber(Levels.GetRequiredXP and Levels.GetRequiredXP(level)) or 1)
 local sp=math.max(0,math.floor(tonumber(ui.skillPoints) or 0))
 local owned=0;for nid,on in pairs(st.nodes or {}) do if on==true and nid~='Start' then owned=owned+1 end end
 local rank=tonumber(A.Rank(st)) or 0
 local rows={
  {'Level',L.Get('Level'),tostring(level),P.text,bar=xp/req},
  {'XP',T('HomeXP','Experience'),string.format('%d / %d',math.floor(xp),math.floor(req)),P.text},
  {'SP',T('HomeSP','Skill points'),tostring(sp),sp>0 and amber or P.text},
  {'Nodes',T('HomeNodes','Nodes'),tostring(owned),P.text},
  {'Archetype',T('HomeArchetype','Build'),arch.title,arch.color},
  {'Survived',T('HomeSurvived','Survived'),tostring(v.survived),P.text},
  {'Kills',T('HomeKills','Zombies killed'),tostring(v.kills),P.text},
  {'Prestige',T('HomePrestige','Prestige rank'),tostring(rank),rank>0 and gold or P.text},
  {'Weight',T('HomeWeight','Carried weight'),string.format('%.1f / %.0f',v.weight,v.maxWeight),v.maxWeight>0 and v.weight>v.maxWeight and red or P.text},
 }
 -- v0.10.78: the main trader (highest relationship among the unlocked traders) right under the build.
 if H.TradersShown() then for i,row in ipairs(rows) do if row[1]=='Archetype' then table.insert(rows,i+1,H.MainTraderFact());break end end end
 if type(v.temperature)=='number' then rows[#rows+1]={'Temp',T('HomeTemperature','Body temperature'),string.format('%.1f C',v.temperature),(v.temperature>38 or v.temperature<35) and red or P.text} end
 rows[#rows+1]={'Reset',T('HomeResets','Reset points'),tostring(math.max(0,math.floor(tonumber(st.resetPoints) or 0))),P.text}
 local ok,M=pcall(require,'PRPGE_StandaloneHUD')
 local d=ok and type(M)=='table' and M.WorldDanger and safe(M.WorldDanger)
 if d and d.enabled then rows[#rows+1]={'Danger',L.Get('WorldDanger'),string.format(T('HomeStage','Stage %d / 5'),d.stage or 1),PDA.ThemeColor and PDA.ThemeColor() or P.accent} end
 -- 1.0.4: only the facts of the features that are on
 local keep,tree,prest={},H.TreeOn(),H.PrestigeOn()
 for _,row in ipairs(rows) do
  if (tree or not H.TREE_FACTS[row[1]]) and (prest or row[1]~='Prestige') then keep[#keep+1]=row end
 end
 return keep
end
local function factRow(ui,row,x,y,w,rh)
 local tex=icon(row[1]);local c=P.accent;local s=rh-4
 ui:drawRect(x,y,w,rh,.35,P.row[1],P.row[2],P.row[3])
 local lb=row.trader and H.TraderLibs()
 if lb and lb.V and lb.V.TraderIcon then lb.V.TraderIcon(ui,row.trader,x+3,y+2,s,1)   -- v0.10.78: the main trader's own icon
 elseif tex then ui:drawTextureScaled(tex,x+3,y+2,s,s,1,c[1],c[2],c[3]) end
 local lx=x+s+9;local avail=w-s-12
 -- v0.10.78: the label keeps its natural width, the value gets the rest (long class names stay readable).
 local lw0=width(row[2]);local vroom=math.max(avail*.45,avail-lw0-10);local vw=math.min(width(row[3]),vroom)
 line(ui,row[2],lx,y+(rh-lh())/2,avail-vw-8,P.muted)
 line(ui,row[3],x+w-6-vw,y+(rh-lh())/2,vroom,row[4] or P.text)
 if row.bar then ui:drawRect(lx,y+rh-2,(w-(lx-x)-6)*clamp(row.bar,0,1),2,.9,amber[1],amber[2],amber[3]) end
end
-- v0.10.100: a prestige profession shows its own emblem (the one on the tree, original art), alive like on the
-- tree: a breathing glow, a shockwave every 3.2 s, two counter-rotating spark rings and rising embers.
local emTex={}
local function etex(p) if emTex[p]==nil then emTex[p]=getTexture(p) or false end;return emTex[p] or nil end
function H.PrestigeEmblem(ui,e,x,y,size)
 local anim=PDA.Animated();local t=anim and now() or 0
 local cx,cy=x+size/2,y+size/2;local ph=t*1.15;local pulse=anim and (.5+.5*math.sin(ph)) or .5
 local halo=etex('media/ui/RPGSkillTree/RPG_RevealGlow_Legendary.png') or etex('media/ui/RPGSkillTreeExpanded/PRPGE_PDA_Glow.png')
 if halo then
  local g=size*(1.30+.10*pulse);ui:drawTextureScaled(halo,cx-g/2,cy-g/2,g,g,.50+.16*pulse,1,.70,.25)
  if anim then local w=t%3.2/3.2;local r2=size*(.95+.55*w);ui:drawTextureScaled(halo,cx-r2/2,cy-r2/2,r2,r2,.42*(1-w)*(1-w),1,.82,.42) end
 end
 local disc=etex('media/ui/RPGSkillTreeExpanded/PRPGE_UI_Circle.png')
 local rim=anim and (.82+.18*math.sin(ph*2.3)) or 1
 if disc then
  ui:drawTextureScaled(disc,cx-size*.50,cy-size*.50,size,size,1,.33*rim,.22*rim,.08*rim)
  ui:drawTextureScaled(disc,cx-size*.46,cy-size*.46,size*.92,size*.92,1,.0392,.0417,.0429)
 end
 local icon=etex('media/ui/RPGSkillTreeExpanded/PRPGE_Apex_'..tostring(e.code)..'.png')
 if icon then ui:drawTextureScaled(icon,cx-size*.49,cy-size*.49,size*.98,size*.98,1,1,.88,.61) end
 if disc and anim then
  local spark=math.max(1.5,math.min(4,size*.035))
  for i=1,6 do
   for k=0,2 do
    local a=ph*.45-k*.12+i*math.pi/3;local rr=size*(.51+.02*math.sin(ph+i));local s=spark*(1-k*.25)
    ui:drawTextureScaled(disc,cx+math.cos(a)*rr-s/2,cy+math.sin(a)*rr-s/2,s,s,(.50+.40*pulse)*(1-k*.32),gold[1],gold[2],gold[3])
   end
  end
  for i=1,10 do
   local a=-ph*.28+i*math.pi/5;local rr=size*(.58+.02*math.sin(ph*1.7+i*.9));local s=spark*.7
   ui:drawTextureScaled(disc,cx+math.cos(a)*rr-s/2,cy+math.sin(a)*rr-s/2,s,s,.25+.35*(.5+.5*math.sin(ph*2+i)),1,.92,.70)
  end
  for i=1,5 do
   local u=(t*.35+i*.2)%1;local ex=cx+math.sin(i*2.1+t*.9)*size*.26;local ey=cy+size*(.42-.95*u);local s=spark*(1.1-.6*u)
   ui:drawTextureScaled(disc,ex-s/2,ey-s/2,s,s,.55*(1-u),1,.62+.25*(1-u),.22)
  end
 end
end
local function emblem(ui,e,x,y,size)
 if e.tier==4 then return H.PrestigeEmblem(ui,e,x,y,size) end
 local def=R.NODES[e.node or ''];local c=e.color
 local glow=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_PDA_Glow.png')
 if glow then ui:drawTextureScaled(glow,x-size*.35,y-size*.35,size*1.7,size*1.7,.30,c[1],c[2],c[3]) end
 if def then
  local tex=getTexture(def.kind=='feature' and def.image or 'media/ui/RPGSkillTreeExpanded/'..tostring(def.image))
  local k=Frames.Inner(def) or .64;local is=size*k   -- v0.10.112: fills the frame ring
  if tex then ui:drawTextureScaled(tex,x+(size-is)/2,y+(size-is)/2,is,is,1,1,1,1) end
  Frames.Draw(ui,def,x+size/2,y+size/2,size,true,true)
 end
end
-- v0.10.50 CLASS RANK: only the ranks the survivor reached (nothing else with no
-- rank yet). Every position comes from the panel size alone - never from the
-- class texts - so stepping from one class to another keeps the emblem, title,
-- pips, description and progress in exactly the same place and size.
function H.RankEntries(nodes)
 local list=H.Ranks(nodes);return list,#list
end
local function arrowKey(ui,kr,dir,hov,c,enabled)
 local a=enabled and 1 or .30
 Skin.Rounded(ui,kr.x,kr.y,kr.w,kr.h,6,hov and enabled and P.buttonHover or P.button,1)
 ui:drawRectBorder(kr.x,kr.y,kr.w,kr.h,(hov and enabled and .95 or .55)*a,c[1],c[2],c[3])
 local cx,cy=kr.x+kr.w/2,kr.y+kr.h/2;local s=math.min(kr.w,kr.h)*.22
 for o=0,1 do
  ui:drawLineRect(cx-dir*s*.6+o,cy-s,cx+dir*s*.6+o,cy,c[1],c[2],c[3],a);ui:drawLineRect(cx+dir*s*.6+o,cy,cx-dir*s*.6+o,cy+s,c[1],c[2],c[3],a)
 end
end
-- Fixed layout of the rank panel (depends only on the panel rectangle).
function H.RankLayout(r,top,foot)
 local L={}
 local kh=math.max(26,lh()+12)
 L.nav={x=r.x+14,y=top,w=r.w-28,h=kh}
 L.left={x=L.nav.x,y=top,w=kh+8,h=kh,dir=-1};L.right={x=L.nav.x+L.nav.w-kh-8,y=top,w=kh+8,h=kh,dir=1}
 foot=foot or lh()*3+20   -- v0.10.78: room for the next milestone on its own line (v0.10.111: the caller says)
 L.footY=r.y+r.h-foot
 local bodyY=top+kh+10;local bodyH=L.footY-8-bodyY
 L.size=math.floor(clamp(math.min(bodyH,r.w*.30),72,150))
 L.emblem={x=r.x+20,y=bodyY+math.floor((bodyH-L.size)/2),w=L.size,h=L.size}
 L.tx=L.emblem.x+L.size+20;L.tw=r.x+r.w-16-L.tx
 L.bodyY,L.bodyH=bodyY,bodyH
 -- Text block: tier, title, pips, then a fixed number of description lines.
 local head=lh()+2+lh(UIFont.Large)+6+12
 L.lines=math.max(0,math.min(5,math.floor((bodyH-head)/(lh()+1))))
 -- v0.10.100: a short panel puts the emblem at the top so the description can go on under it
 L.compact=L.lines<4
 if L.compact then
  L.size=math.floor(clamp(math.min(bodyH*.62,r.w*.24),56,110))
  L.emblem={x=r.x+20,y=bodyY+4,w=L.size,h=L.size}
  L.tx=L.emblem.x+L.size+20;L.tw=r.x+r.w-16-L.tx;L.ty=bodyY
 else
  local blockH=head+L.lines*(lh()+1)
  L.ty=bodyY+math.floor((bodyH-blockH)/2)
 end
 L.fullX=r.x+14;L.fullW=r.w-28;L.bottom=L.footY-8
 return L
end
-- v0.10.100: the description, word by word: beside the emblem while there is room, then under it across the whole
-- panel; the last line that fits ends with "..." only when the text still goes on.
function H.FlowLines(s,L,ty,em)
 local under=em.y+em.h+10
 local function col(y) if y+lh()>under then return L.fullX,L.fullW end;return L.tx,L.tw end
 local rows,cur,y={},'',ty
 local ws,js=Words.Split(s)
 for i,word in ipairs(ws) do
  local _,w=col(y);local cand=cur=='' and word or cur..js[i]
  if cur~='' and width(cand)>w then rows[#rows+1]={s=cur,y=y};y=y+lh()+1;cur=word else cur=cand end
 end
 if cur~='' then rows[#rows+1]={s=cur,y=y} end
 local out={}
 for i,r in ipairs(rows) do
  if r.y+lh()>L.bottom then break end
  local x,w=col(r.y);out[#out+1]={s=r.s,x=x,y=r.y,w=w}
 end
 if #out==#rows then return out,true end
 -- too long for the room: the text is wrapped to the narrowest visible row and scrolls up one line every
 -- 2.5 s (a pause at the start and at the end), so all of it can be read
 local slots={};local y=ty;while y+lh()<=L.bottom do local x,w=col(y);slots[#slots+1]={x=x,y=y,w=w};y=y+lh()+1 end
 if #slots==0 then return {},false end
 local mw=slots[1].w;for _,sl in ipairs(slots) do mw=math.min(mw,sl.w) end
 local lines=wrapLines(s,mw);local extra=math.max(0,#lines-#slots)
 local step=PDA.Animated() and math.floor(now()/2.5)%(extra+3) or 0
 local off=math.max(0,math.min(extra,step-1))
 local res={}
 for i,sl in ipairs(slots) do
  local txt=lines[i+off];if not txt then break end
  if i==#slots and lines[i+off+1] and not PDA.Animated() then txt=txt..' ...' end
  res[#res+1]={s=txt,x=sl.x,y=sl.y,w=sl.w}
 end
 return res,false   -- second value: the whole text fits at once
end
function H.RenderRanks(ui,r,st)
 local ranks,n=H.RankEntries(st.nodes)
 ui._rankRect=r
 local idx=H.RankIndex(ui,n);local e=ranks[idx]
 local accent=e and e.color or P.accent
 local top=panel(ui,r,T('HomeRank','CLASS RANK'),accent)
 ui._rankPills={};ui._rankArrows={};ui._rankShown=e;ui._rankCount=n
 if not e then
  -- No rank yet: only the explanation, centred.
  local tw=r.w-60;local lines=wrapLines(T('RankNoneInfo','Reach the Proficiency of a class (node VI) to register your rank. Mastery, hybrid Mastery and prestige follow.'),tw)
  local title=T('RankNone','NO RANK YET');local blockH=lh(UIFont.Medium)+10+#lines*(lh()+2)
  local y=top+math.max(0,(r.y+r.h-top-blockH)/2)
  local w=math.min(width(title,UIFont.Medium),tw);line(ui,title,r.x+(r.w-w)/2,y,tw,P.text,UIFont.Medium);y=y+lh(UIFont.Medium)+10
  for _,ln in ipairs(lines) do local lw=math.min(width(ln),tw);line(ui,ln,r.x+(r.w-lw)/2,y,tw,P.muted);y=y+lh()+2 end
  return
 end
 -- v0.10.111: the footer first, so the body gets all the room the footer does not need
 local foot={label=(e.tier==4 and T('RankPrestigeNodes','Prestige nodes') or e.tier==3 and T('RankHybridNodes','Hybrid nodes') or T('RankClassNodes','Class nodes'))..'  '..(e.have or 0)..' / '..(e.total or 0),nxt=H.NextStep(e)}
 foot.lw,foot.nw=width(foot.label),width(foot.nxt);foot.one=foot.lw+foot.nw+40<=r.w-28
 if not foot.one then foot.nl=wrapLines(foot.nxt,r.w-28) end
 local frows=foot.one and 1 or 1+math.min(2,#foot.nl)
 local L=H.RankLayout(r,top,(frows-1)*(lh()+3)+lh()+24)
 local mx,my=getMouseX()-ui:getAbsoluteX(),getMouseY()-ui:getAbsoluteY()
 local function hov(k) return mx>=k.x and my>=k.y and mx<k.x+k.w and my<k.y+k.h end
 -- Navigator: < [class name  n/N] >, arrows only work with several ranks.
 local nav=L.nav;local many=n>1
 Skin.Rounded(ui,nav.x,nav.y,nav.w,nav.h,6,P.row,.55)
 arrowKey(ui,L.left,-1,hov(L.left),accent,many);arrowKey(ui,L.right,1,hov(L.right),accent,many)
 if many then ui._rankArrows={L.left,L.right} end
 local midX=L.left.x+L.left.w+10;local midW=L.right.x-10-midX
 local count=idx..' / '..n;local cw=width(count)
 ui:drawRect(midX,nav.y+nav.h/2-5,4,10,1,accent[1],accent[2],accent[3])
 line(ui,e.title,midX+10,nav.y+(nav.h-lh())/2,midW-cw-24,P.text)
 line(ui,count,midX+midW-cw,nav.y+(nav.h-lh())/2,cw+2,P.muted)
 -- Time until the next rank (still while the mouse is over the panel).
 local auto=ui._rankAuto
 if many and auto and not (PDA.Pref and PDA.Pref('rankrotate')==0) then
  local k=auto.over and 0 or clamp((now()-auto.at)/H.ROTATE,0,1)
  ui:drawRect(midX,nav.y+nav.h-3,midW*k,2,.8,accent[1],accent[2],accent[3])
 end
 -- Emblem on the left, the whole text on its right (v0.10.111: nothing under the emblem, nothing cut). The footer
 -- takes only the rows it needs; the text tries the large then medium then small title font and a description
 -- size from 100 % down to 85 % (the PDA's smallest legible text), then a smaller emblem, until tier, title, pips and description all fit.
 local em={x=r.x+20}
 local bodyY,bodyB=L.bodyY,L.footY-8;local bodyH=bodyB-bodyY
 local blurb=e.tier==4 and T('Blurb_PP_'..tostring(e.code),T('Blurb_Prestige','A permanent ascension profession: it survives every prestige cycle and tree reset.')) or T('Blurb_'..e.code,'')
 local base=math.floor(clamp(math.min(bodyH,r.w*.24),48,150))
 local fit
 for _,size in ipairs({base,math.floor(base*.8),math.max(48,math.floor(base*.62)),48}) do
  local tx=em.x+size+20;local tw=r.x+r.w-16-tx
  for _,tf in ipairs({UIFont.Large,UIFont.Medium,UIFont.Small}) do
   local tl=wrapLines(e.title,tw,tf)
   if #tl<=2 then
    for _,ds in ipairs({1,.92,.85}) do
     local dl=wrapLines(blurb,tw/ds);local dh=lh()*ds+1
     local h=lh()+2+#tl*lh(tf)+6+5+8+#dl*dh
     if h<=bodyH then fit={size=size,tx=tx,tw=tw,tf=tf,tl=tl,ds=ds,dl=dl,dh=dh,h=h};break end
    end
   end
   if fit then break end
  end
  if fit then break end
 end
 local scroll=false
 if not fit then   -- a very small screen: the smallest set, and the description scrolls in the column
  local size=48;local tx=em.x+size+20;local tw=r.x+r.w-16-tx
  local tl=wrapLines(e.title,tw,UIFont.Small);while #tl>2 do tl[2]=tl[2]..' '..table.remove(tl,3) end
  local ds=.85;local dl=wrapLines(blurb,tw/ds);local dh=lh()*ds+1
  fit={size=size,tx=tx,tw=tw,tf=UIFont.Small,tl=tl,ds=ds,dl=dl,dh=dh,h=bodyH};scroll=true
 end
 em.w,em.h=fit.size,fit.size;em.y=bodyY+math.floor((bodyH-fit.size)/2)
 ui:drawRect(em.x-6,em.y-6,em.w+12,em.h+12,.35,P.well[1],P.well[2],P.well[3])
 emblem(ui,e,em.x,em.y,fit.size)
 ui._rankText={x=fit.tx,w=fit.tw,emblemRight=em.x+em.w,scale=fit.ds,scroll=scroll}
 -- the text starts level with the top of the emblem (fixed rows: the card does not jump between ranks);
 -- a longer text moves up only as far as it needs
 local ty=em.y;if ty+fit.h>bodyB then ty=math.max(bodyY,bodyB-fit.h) end
 line(ui,H.TierName(e),fit.tx,ty,fit.tw,gold,UIFont.Small);ty=ty+lh()+2
 for _,s in ipairs(fit.tl) do line(ui,s,fit.tx,ty,fit.tw,e.color,fit.tf);ty=ty+lh(fit.tf) end
 ty=ty+6
 for i=1,4 do
  local on=i<=e.tier;ui:drawRect(fit.tx+(i-1)*24,ty,20,5,on and 1 or .25,on and gold[1] or .4,on and gold[2] or .4,on and gold[3] or .4)
 end
 ty=ty+5+8
 local rows=math.max(1,math.floor((bodyB-ty)/fit.dh+.01));local off=0
 if not scroll then rows=#fit.dl end   -- v0.10.113: it fits: every line (rounding dropped the last one)
 if scroll and #fit.dl>rows then
  local extra=#fit.dl-rows;local step=PDA.Animated() and math.floor(now()/2.5)%(extra+3) or 0
  off=math.max(0,math.min(extra,step-1))
 end
 local sc=fit.ds*ts()
 for i=1,math.min(rows,#fit.dl) do
  local s=fit.dl[i+off];if not s then break end
  ui:drawTextZoomed(s,fit.tx,ty,sc,P.muted[1],P.muted[2],P.muted[3],1,UIFont.Small);ty=ty+fit.dh
 end
 -- Footer: path progress and the next milestone, at the bottom (one row when both fit, else the milestone below).
 local by=L.footY
 if foot.one then
  line(ui,foot.label,r.x+14,by,foot.lw,P.text);line(ui,foot.nxt,r.x+r.w-14-foot.nw,by,foot.nw,P.muted)
 else
  line(ui,foot.label,r.x+14,by,r.w-28,P.text)
  for i=1,math.min(2,#foot.nl) do by=by+lh()+3;line(ui,foot.nl[i],r.x+14,by,r.w-28,P.muted) end
 end
 bar(ui,r.x+14,by+lh()+6,r.w-28,6,(e.have or 0)/math.max(1,e.total or 1),e.color)
end
-- Clicks on the rank tabs pick one (auto-rotation pauses for 20 s).
-- v0.10.78: a segmented bar: [left hybrid 6][class 12][right hybrid 6]; hybrids fill outward from the class.
function H.DrawSteps(ui,x,y,w,h,steps,c,pulse)
 local segs={}
 local function add(owned,col,hyb) segs[#segs+1]={on=owned,c=col,hyb=hyb} end
 if steps.left then for i=6,1,-1 do add(steps.left.owned[i],steps.left.color,true) end end
 for i=1,12 do add(steps.class[i],c,false) end
 if steps.right then for i=1,6 do add(steps.right.owned[i],steps.right.color,true) end end
 local n=#segs;local gap=w/n>=6 and 2 or 1;local sw=(w-(n-1)*gap)/n;local lastOn=0
 for k,sg in ipairs(segs) do if sg.on then lastOn=k end end
 for k,sg in ipairs(segs) do
  local sx=x+(k-1)*(sw+gap);local sh=sg.hyb and h-4 or h;local sy=sg.hyb and y+2 or y
  if sg.on then
   local a=(k==lastOn and pulse) or 1
   ui:drawRect(sx,sy,sw,sh,a,sg.c[1],sg.c[2],sg.c[3])
  else ui:drawRect(sx,sy,sw,sh,1,.03,.07,.05);ui:drawRect(sx,sy+sh-1,sw,1,.35,sg.c[1],sg.c[2],sg.c[3]) end
 end
 -- Dividers between the hybrid blocks and the class block.
 if steps.left then local dx=x+6*(sw+gap)-gap/2-1;ui:drawRect(dx,y-2,2,h+4,.9,P.text[1],P.text[2],P.text[3]) end
 if steps.right then local dx=x+(n-6)*(sw+gap)-gap/2-1;ui:drawRect(dx,y-2,2,h+4,.9,P.text[1],P.text[2],P.text[3]) end
end
-- v0.10.78: relationship colour (gold friendly, red hostile) and a small meter centred on 0.
local function relColor(rep) return (rep or 0)<0 and red or gold end
local function relText(lb,e) return lb.TC.TierName(e.tier)..'  '..((e.rep or 0)>0 and '+' or '')..tostring(e.rep or 0) end
local function relMeter(ui,lb,x,y,w,rep)
 local h=4;local mid=x+w/2;ui:drawRect(x,y,w,h,1,P.well[1],P.well[2],P.well[3])
 local v=math.max(lb.TD.REL_MIN,math.min(lb.TD.REL_MAX,rep or 0));local fx=x+w*(v-lb.TD.REL_MIN)/(lb.TD.REL_MAX-lb.TD.REL_MIN);local c=relColor(v)
 if fx>=mid then ui:drawRect(mid,y,fx-mid,h,1,c[1],c[2],c[3]) else ui:drawRect(fx,y,mid-fx,h,1,c[1],c[2],c[3]) end
 ui:drawRect(mid,y-2,1,h+4,.8,P.text[1],P.text[2],P.text[3])
end
local function traderIcon(ui,lb,id,x,y,s,a)
 if lb.V and lb.V.TraderIcon then lb.V.TraderIcon(ui,id,x,y,s,a) end
end
-- Every trader's relationship, two columns of four, the main trader marked; a click opens her page.
function H.RenderTraderRelations(ui,r)
 local lb=H.TraderLibs();local y=panel(ui,r,T('HomeTraders','TRADER RELATIONS'),P.accent)
 local mainId=H.MainTrader()
 local mx,my=getMouseX()-ui:getAbsoluteX(),getMouseY()-ui:getAbsoluteY()
 local order=lb.TD.ORDER
 -- 1.0.4: one column when two would cut the names and the panel is tall enough for every trader in one
 local nw=0;for _,tid in ipairs(order) do local td=lb.TD.Get(tid);nw=math.max(nw,width(td and td.name or tid)) end
 local one=(r.w-38)/2<lh()*2+24+nw and (r.y+r.h-8-y)/#order>=lh()*2+10
 local rows=one and #order or math.ceil(#order/2)
 local cw=one and r.w-28 or math.floor((r.w-28-10)/2);local ch=math.floor(math.min((r.y+r.h-8-y)/rows,lh()*2+26))
 for i,id in ipairs(order) do
  local col=(i<=rows) and 0 or 1;local row=(i-1)%rows
  local cr={x=r.x+14+col*(cw+10),y=y+row*ch,w=cw,h=ch-4}
  local e=lb.TC.Trader(id);local t=lb.TD.Get(id);local open=e and e.unlocked and t and t.active
  local hov=mx>=cr.x and my>=cr.y and mx<cr.x+cr.w and my<cr.y+cr.h
  ui:drawRect(cr.x,cr.y,cr.w,cr.h,hov and .75 or .45,P.row[1],P.row[2],P.row[3])
  local c=C[id] or P.accent
  if id==mainId then ui:drawRectBorder(cr.x,cr.y,cr.w,cr.h,.9,gold[1],gold[2],gold[3]) end
  ui:drawRect(cr.x,cr.y,3,cr.h,open and 1 or .4,c[1],c[2],c[3])
  local s=math.max(16,math.min(cr.h-6,lh()*2+6));traderIcon(ui,lb,id,cr.x+6,cr.y+(cr.h-s)/2,s,open and 1 or .38)
  if not open then icon_(ui,'Lock',cr.x+6+s-12,cr.y+(cr.h-s)/2+s-14,14,amber) end
  local tx=cr.x+s+12;local tw=cr.w-s-18
  line(ui,t and t.name or id,tx,cr.y+3,tw,open and P.text or P.muted)
  if open then
   local rel=relText(lb,e);line(ui,rel,tx,cr.y+5+lh(),tw,relColor(e.rep))
   if cr.h>=lh()*2+16 then relMeter(ui,lb,tx,cr.y+cr.h-7,tw,e.rep) end
  else line(ui,T('TrLockedTag','LOCKED'),tx,cr.y+5+lh(),tw,amber) end
  ui._homeTr[#ui._homeTr+1]={x=cr.x,y=cr.y,w=cr.w,h=cr.h,id=id}
 end
end
-- 1.0.9: the SURVIVOR.NET BANK: the money carried (the world's currency), the bank balance and the BANK key
function H.BankOn() local ok,S=pcall(require,'PRPGE_Settings');return not (ok and type(S)=='table' and S.Get and S.Get('BankEnabled')==false) end
function H.MoneyRow(ui,x,y,w,rh)
 ui._homeBank=nil;if not H.BankOn() then return y end
 local ok,Bk=pcall(require,'PRPGE_PDABank');if not ok or type(Bk)~='table' then return y end
 if not Bk.state or now()-(Bk.state.at or 0)>60 then Bk.Sync(false) end
 local h=rh+5;local mx,my=getMouseX()-ui:getAbsoluteX(),getMouseY()-ui:getAbsoluteY()
 ui:drawRect(x,y,w,h,.35,P.row[1],P.row[2],P.row[3])
 local s=h-6;local tex=icon('Coin');if tex then ui:drawTextureScaled(tex,x+3,y+3,s,s,1,gold[1],gold[2],gold[3]) end
 local label=Bk.T('BankKey','BANK');local kw=math.max(84,width(label)+lh()+30);local kr={x=x+w-kw,y=y,w=kw,h=h}
 local bal=Bk.Balance();local tx=x+s+9;local tw=w-s-kw-16
 line(ui,Bk.Money(Bk.Carried()),tx,y+(h-lh())/2,bal and tw*.48 or tw,gold)
 if bal then line(ui,string.format(Bk.T('HomeBankLine','Bank %s'),Bk.Money(bal)),tx+tw*.5,y+(h-lh())/2,tw*.5,P.muted) end
 local hov=mx>=kr.x and my>=kr.y and mx<kr.x+kr.w and my<kr.y+kr.h
 Skin.Rounded(ui,kr.x,kr.y,kr.w,kr.h,5,hov and P.buttonHover or P.button,1)
 ui:drawRectBorder(kr.x,kr.y,kr.w,kr.h,hov and 1 or .7,gold[1],gold[2],gold[3])
 local g=lh();Bk.Glyph(ui,'Bank',kr.x+8,kr.y+(h-g)/2,g,gold)
 line(ui,label,kr.x+g+14,kr.y+(h-lh())/2,kr.w-g-20,hov and P.text or gold)
 ui._homeBank=kr;return y+h+3
end
function H.Click(ui,x,y)
 local kb=ui._homeBank
 if kb and x>=kb.x and y>=kb.y and x<kb.x+kb.w and y<kb.y+kb.h then
  PDA.Tab='bank';PDA.Sound('Key');if PDA.Transition then pcall(PDA.Transition,ui,T('BankTitle','SURVIVOR.NET BANK')) end;return true
 end
 for _,tr in ipairs(ui._homeTr or {}) do
  if x>=tr.x and y>=tr.y and x<tr.x+tr.w and y<tr.y+tr.h then
   local lb=H.TraderLibs()
   if lb and lb.V and lb.V.state then lb.V.state.sel=tr.id;lb.V.state.page='shop' end
   PDA.Tab='traders';PDA.Sound('Key');return true
  end
 end
 for _,kr in ipairs(ui._homeTurn or {}) do
  if x>=kr.x and y>=kr.y and x<kr.x+kr.w and y<kr.y+kr.h then Portrait.Rotate(ui._homeModel,kr.dir);PDA.Sound('Key');return true end
 end
 for _,pr in pairs(ui._rankPills or {}) do
  if x>=pr.x and y>=pr.y and x<pr.x+pr.w and y<pr.y+pr.h then ui._rankPick={i=pr.i,at=now()};PDA.Sound('Key');return true end
 end
 -- v0.10.49: arrows step through every class (wraps around).
 for _,kr in ipairs(ui._rankArrows or {}) do
  if x>=kr.x and y>=kr.y and x<kr.x+kr.w and y<kr.y+kr.h then
   H.RankStep(ui,kr.dir);PDA.Sound('Key');return true
  end
 end
 return false
end
function H.Render(ui)
 local p=getSpecificPlayer and getSpecificPlayer(0);if not p then return end
 local st=ui._snapshot or {};local t=now();local anim=PDA.Animated()
 local r=PDA.PageRect(ui);local gap=14
 -- 1.0.4: the middle column (class rank and affinity: skill tree; trader relations: traders) only when one of them
 -- is on; without it the survivor and the vital signs share the page
 local tree=H.TreeOn();local showTr=H.TradersShown();local midOn=tree or showTr
 local lw,rw,mw
 if midOn and tree then lw=clamp(math.floor(r.w*.27),230,340);rw=clamp(math.floor(r.w*.30),250,380);mw=r.w-lw-rw-gap*2
 elseif midOn then lw=clamp(math.floor(r.w*.26),230,340);rw=clamp(math.floor(r.w*.36),260,460);mw=r.w-lw-rw-gap*2   -- the trader grid needs less room
 else lw=math.floor((r.w-gap)*.46);rw=r.w-gap-lw;mw=-gap end
 local left={x=r.x,y=r.y,w=lw,h=r.h};local mid={x=r.x+lw+gap,y=r.y,w=mw,h=r.h};local right={x=mid.x+mw+gap,y=r.y,w=rw,h=r.h}
 local id=H.Identity(p);local arch=H.Archetype(st.nodes);local v=H.Vitals(p)
 ---------------- Left: survivor, live model and facts with icons.
 local y=panel(ui,left,T('HomeSurvivor','SURVIVOR'),P.accent)
 local facts=H.Facts(ui,p,st,v,arch);local rh=math.max(20,lh()+6)
 local nameH=lh(UIFont.Medium)+4+(id.profession~='' and rh+3 or 0)+8+(H.BankOn() and rh+8 or 0)   -- 1.0.9: the money row
 local mh=clamp(left.y+left.h-12-y-nameH-#facts*(rh+3),150,360);local well={x=left.x+12,y=y,w=left.w-24,h=mh}
 ui:drawRect(well.x,well.y,well.w,well.h,.85,P.well[1],P.well[2],P.well[3])
 local glow=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_PDA_Glow.png')
 if glow then ui:drawTextureScaled(glow,well.x,well.y+well.h*.2,well.w,well.h*.9,.22,arch.color[1],arch.color[2],arch.color[3]) end
 -- Holographic floor ring under the survivor.
 local ring=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_PDA_Ring.png')
 if ring then
  local k=anim and (t%2.5)/2.5 or .5;local rx=well.w*(.25+.15*k)
  ui:drawTextureScaled(ring,well.x+well.w/2-rx,well.y+well.h-26-rx*.25,rx*2,rx*.5,.5*(1-k)+.15,arch.color[1],arch.color[2],arch.color[3])
 end
 local kh=26
 -- v0.10.51: a little lower, standing on the floor ring.
 H.Model(ui,well.x+4,well.y+4+math.floor(well.h*.06),well.w-8,well.h-12-kh,true)
 -- Turn keys and hint under the survivor (drag the model to turn it too).
 ui._homeTurn={}
 local mx,my=getMouseX()-ui:getAbsoluteX(),getMouseY()-ui:getAbsoluteY()
 for i,dir in ipairs({-1,1}) do
  local kr={x=i==1 and well.x+8 or well.x+well.w-8-kh,y=well.y+well.h-kh-6,w=kh,h=kh,dir=dir}
  local hov=mx>=kr.x and my>=kr.y and mx<kr.x+kr.w and my<kr.y+kr.h
  Skin.Rounded(ui,kr.x,kr.y,kr.w,kr.h,5,hov and P.buttonHover or P.button,1)
  ui:drawRectBorder(kr.x,kr.y,kr.w,kr.h,hov and .9 or .5,P.accent[1],P.accent[2],P.accent[3])
  local c=P.accent;local cx,cy=kr.x+kr.w/2,kr.y+kr.h/2
  ui:drawLineRect(cx-dir*4,cy-6,cx+dir*4,cy,c[1],c[2],c[3],1);ui:drawLineRect(cx+dir*4,cy,cx-dir*4,cy+6,c[1],c[2],c[3],1)
  ui._homeTurn[#ui._homeTurn+1]=kr
 end
 for _,c in ipairs({{well.x,well.y,1,1},{well.x+well.w,well.y,-1,1},{well.x,well.y+well.h,1,-1},{well.x+well.w,well.y+well.h,-1,-1}}) do
  ui:drawRect(c[3]>0 and c[1] or c[1]-12,c[4]>0 and c[2] or c[2]-2,12,2,.9,arch.color[1],arch.color[2],arch.color[3])
  ui:drawRect(c[3]>0 and c[1] or c[1]-2,c[4]>0 and c[2] or c[2]-12,2,12,.9,arch.color[1],arch.color[2],arch.color[3])
 end
 y=well.y+well.h+8
 line(ui,id.name~='' and id.name or '-',left.x+14,y,left.w-28,P.text,UIFont.Medium);y=y+lh(UIFont.Medium)+4
 y=H.MoneyRow(ui,left.x+12,y,left.w-24,rh)   -- 1.0.9: the money carried and the BANK key
 if id.profession~='' then factRow(ui,{'Profession',T('HomeProfession','Profession'),id.profession,P.text},left.x+12,y,left.w-24,rh);y=y+rh+3 end
 ui._homeFacts={};ui._lists={}
 for _,row in ipairs(H.ListView(ui,'facts',facts,left,y,rh+3,left.y+left.h-8)) do
  factRow(ui,row,left.x+12,y,left.w-26,rh);y=y+rh+3;ui._homeFacts[#ui._homeFacts+1]=row[1]
 end
 ui._homeFactsBottom=y
 ---------------- Middle: class rank + class affinity.
 -- v0.10.78: the rank panel is compact; under the class affinity a panel with every trader's
 -- relationship (the main trader is a SURVIVOR fact). Heights come from the text height, so nothing overlaps.
 if showTr then local lb=H.TraderLibs();if not lb.TC.state or now()-(lb.TC.state.at or 0)>30 then lb.TC.Sync(false) end end
 local fixedRow=clamp(math.floor(lh()+8),18,28)
 local affH=10+lh()+12+#Model.ORDER*fixedRow+10
 local trH=showTr and math.floor(10+lh()+12+4*(lh()*2+14)+8) or 0
 local profMin=300
 if showTr then PDA.PAGE_MIN.home=math.max(900,math.ceil(profMin+affH+trH+gap*2)) else PDA.PAGE_MIN.home=900 end
 local profH=showTr and clamp(mid.h-affH-trH-gap*2,profMin,math.max(profMin,math.floor(mid.h*.40))) or math.floor(mid.h*.46)
 local prof={x=mid.x,y=mid.y,w=mid.w,h=profH}
 ui._homeTr={};ui._homeHybridLabel={}
 if not tree then
  -- 1.0.4: no skill tree: no class rank or affinity; the trader relations (if on) take the whole column
  if showTr then PDA.PAGE_MIN.home=900;H.RenderTraderRelations(ui,{x=mid.x,y=mid.y,w=mid.w,h=mid.h}) end
 else
 H.RenderRanks(ui,prof,st)
 local aff={x=mid.x,y=prof.y+prof.h+gap,w=mid.w,h=showTr and math.floor(affH) or mid.h-prof.h-gap}
 y=panel(ui,aff,T('HomeAffinity','CLASS AFFINITY'),P.accent)
 local maxScore=1;for _,c in ipairs(Model.ORDER) do maxScore=math.max(maxScore,arch.score[c] or 0) end
 local rowH=showTr and fixedRow or math.max(16,math.floor((aff.y+aff.h-12-y)/#Model.ORDER))
 local affNodes=H.AffinityNodes(st.nodes)   -- v0.10.80
 -- v0.10.88: the bars start right after the longest class name (not at a fixed third of the panel).
 local nameW=0;for _,code in ipairs(Model.ORDER) do nameW=math.max(nameW,width(L.Class(code))) end
 local hyb=arch.kind=='hybrid' and arch.classes or nil;ui._homeHybridLabel={}
 for i,code in ipairs(Model.ORDER) do
  local yy=y+(i-1)*rowH;local c=C[code];local s=arch.score[code] or 0
  local lead=arch.classes and (arch.classes[1]==code or arch.classes[2]==code)
  ui:drawRect(aff.x+14,yy+3,4,rowH-6,1,c[1],c[2],c[3])
  local labelW=math.min(math.floor(aff.w*.36),math.ceil(nameW)+14)
  line(ui,L.Class(code),aff.x+24,yy+(rowH-lh())/2,labelW-12,lead and c or P.text)
  -- v0.10.80: one plain bar per class - how many of the nodes that give it affinity you own (class, mixed
  -- and hybrid nodes) - and the count; full = the affinity maxed.
  local an=affNodes[code] or {own=0,total=1};local own,total=an.own,math.max(1,an.total)
  local val=own..' / '..total;local vw=width(total..' / '..total)
  local bx=aff.x+24+labelW;local bw=aff.w-24-labelW-vw-28
  local bh=clamp(math.floor(rowH-8),10,math.floor(lh()+4));local by=yy+(rowH-bh)/2
  -- v0.10.88: a class of the hybrid you are in glows (pulsing halo in its colour).
  local inHyb=hyb and (hyb[1]==code or hyb[2]==code)
  if inHyb then
   local g=anim and (.5+.5*math.sin(t*2.6+i)) or .6
   for k=3,1,-1 do ui:drawRectBorder(bx-k,by-k,bw+2*k,bh+2*k,(.10+.22*g)*(4-k)/3,c[1],c[2],c[3]) end
  end
  ui:drawRect(bx,by,bw,bh,.9,P.row[1],P.row[2],P.row[3])
  if own>0 then ui:drawRect(bx,by,bw*math.min(own,total)/total,bh,(anim and (lead or inHyb)) and (.80+.20*math.sin(t*3+i)) or 1,c[1],c[2],c[3]) end
  -- one tick per node that gives this class affinity (36): marks, not gaps
  for k=1,total-1 do
   local tx=math.floor(bx+bw*k/total);local filled=k<own
   ui:drawRect(tx,by+1,1,bh-2,filled and .45 or .30,filled and 0 or c[1]*.6,filled and 0 or c[2]*.6,filled and 0 or c[3]*.6)
  end
  if own>=total then ui:drawRectBorder(bx-1,by-1,bw+2,bh+2,1,gold[1],gold[2],gold[3]) end
  -- maxed and inside the hybrid: the hybrid specialty's name in the middle of the bar
  if inHyb and own>=total and arch.code then
   local name=L.Class(arch.code);local nw=math.min(width(name),bw-12);local nx=bx+(bw-nw)/2;local ny=by+(bh-lh())/2
   line(ui,name,nx+1,ny+1,bw-12,{0,0,0},nil,.7);line(ui,name,nx,ny,bw-12,{.02,.05,.03})
   ui._homeHybridLabel[code]=name
  end
  line(ui,val,aff.x+aff.w-14-width(val),yy+(rowH-lh())/2,vw,lead and c or own>0 and P.text or P.muted)
 end
 ui._homeTr={}
 if showTr then
  local ty=aff.y+aff.h+gap
  H.RenderTraderRelations(ui,{x=mid.x,y=ty,w=mid.w,h=mid.y+mid.h-ty})
 end
 end   -- 1.0.4: skill tree on
 ---------------- Right: vital signs. Health and endurance stand apart with a
 ---------------- live heart trace; every other stat keeps one row format.
 -- v0.10.103: tall enough for every stat at the current text size (large text, XXL PDA: no scroll bar)
 local nrest=0;for _,s in ipairs(v.stats) do if s.key~='HEALTH' and s.key~='ENDURANCE' then nrest=nrest+1 end end
 local gch=math.max(54,lh(UIFont.Large)+lh()+16)
 local gneed=(gch-22)+16+math.max(width(T('HomeHealth','Health')),width(T('HomeEndurance','Endurance')),tm():MeasureStringX(UIFont.Large,'100%')*ts())+14
 local stack=(right.w-24-8)/2<gneed   -- 1.0.4: too narrow for two gauges side by side: one above the other
 local need=(lh()+22)+gch+6+(stack and gch+6 or 0)+40+8+nrest*(lh()+2)+8
 local vit={x=right.x,y=right.y,w=right.w,h=math.floor(clamp(need,right.h*.56,right.h*.72))}
 y=panel(ui,vit,T('HomeVitals','VITAL SIGNS'),P.accent)
 local by={};for _,s in ipairs(v.stats) do by[s.key]=s end
 local hp=v.health;local en=by.ENDURANCE and by.ENDURANCE.value or 1
 ui._homeVitals={}
 -- Core gauges.
 local cw=stack and vit.w-24 or math.floor((vit.w-24-8)/2);local ch=gch
 local heart=H.Heart(v)
 for i,g in ipairs({{key='HEALTH',icon='Heart',label=T('HomeHealth','Health'),value=hp,bad=false},{key='ENDURANCE',icon='Endurance',label=T('HomeEndurance','Endurance'),value=en,bad=false}}) do
  local gx=stack and vit.x+12 or vit.x+12+(i-1)*(cw+8);local col=H.VitalColor(g)
  local y=stack and y+(i-1)*(ch+6) or y
  ui:drawRect(gx,y,cw,ch,.55,P.row[1],P.row[2],P.row[3]);ui:drawRectBorder(gx,y,cw,ch,.6,col[1],col[2],col[3])
  local is=ch-22;local s2,ox,oy,ia=is,0,0,1
  if i==1 then s2=is*(1+.12*heart.kick)
  else
   local mv=H.Motion();local tt=now()
   if PDA.Animated() and mv==1 then oy=math.sin(tt*6)*1.5
   elseif PDA.Animated() and mv==2 then ox=math.cos(tt*9)*1.4;oy=math.sin(tt*13)*2.4;ia=.78+.22*math.sin(tt*21) end
  end
  icon_(ui,g.icon,gx+8+(is-s2)/2+ox,y+6+(is-s2)/2+oy,s2,col,ia)
  line(ui,g.label,gx+is+16,y+6,cw-is-22,P.muted)
  local pct=math.floor(g.value*100+.5)..'%'
  line(ui,pct,gx+is+16,y+8+lh(),cw-is-22,col,UIFont.Large)
  bar(ui,gx+6,y+ch-9,cw-12,4,g.value,col)
  ui._homeVitals[#ui._homeVitals+1]={key=g.key,value=g.value,core=true}
 end
 y=y+(stack and 2 or 1)*(ch+6)
 -- Heart monitor strip.
 local eh=math.max(40,math.floor(vit.h*.13))
 local room=vit.y+vit.h-8-(y+8)-nrest*(lh()+2)   -- v0.10.103: a shorter heart trace before any stat scrolls
 if room<eh then eh=math.max(18,room) end
 local er={x=vit.x+12,y=y,w=vit.w-24,h=eh}
 H.DrawECG(ui,er,heart)
 ui._homeHeart=heart
 y=y+eh+8
 -- Every other stat: icon, label, bar (amount), %.
 local rest={};for _,s in ipairs(v.stats) do if s.key~='HEALTH' and s.key~='ENDURANCE' then rest[#rest+1]=s end end
 local vh=math.max(lh()+2,math.min(lh()+8,math.floor((vit.y+vit.h-8-y)/math.max(1,#rest))))
 local pw=width('100%')
 for _,s in ipairs(H.ListView(ui,'vitals',rest,vit,y,vh,vit.y+vit.h-4)) do
  local col=H.VitalColor(s)
  local lw2=math.floor((vit.w-28)*.40);local pct=math.floor(s.value*100+.5)..'%'
  icon_(ui,H.VITAL_ICON[s.key] or 'Heart',vit.x+14,y+(vh-(vh-4))/2,vh-4,P.accent)
  line(ui,s.label,vit.x+18+vh,y+(vh-lh())/2,lw2-vh-8,P.muted)
  local bw=vit.w-28-lw2-pw-10
  bar(ui,vit.x+14+lw2,y+vh/2-3,bw,6,s.value,col)
  line(ui,pct,vit.x+vit.w-14-width(pct),y+(vh-lh())/2,pw,col)
  ui._homeVitals[#ui._homeVitals+1]={key=s.key,value=s.value,x=vit.x+14+lw2,w=bw}
  y=y+vh
 end
 local cond={x=right.x,y=vit.y+vit.h+gap,w=right.w,h=math.floor((right.h-vit.h-gap*2)*.45)}
 local hurt=v.bitten>0 or v.bleeding>0 or v.infected==true
 y=panel(ui,cond,T('HomeCondition','CONDITION'),hurt and red or P.accent)
 local crow={{T('HomeBleeding','Bleeding'),tostring(v.bleeding),v.bleeding>0},{T('HomeScratched','Scratches'),tostring(v.scratched),false},
  {T('HomeBitten','Bites'),tostring(v.bitten),v.bitten>0}}
 if v.deep then crow[#crow+1]={T('HomeDeep','Deep wounds'),tostring(v.deep),v.deep>0} end
 if v.fractures then crow[#crow+1]={T('HomeFractures','Fractures'),tostring(v.fractures),v.fractures>0} end
 if v.infected~=nil then crow[#crow+1]={T('HomeInfection','Infection'),v.infected and T('HomeYes','YES') or T('HomeNo','No'),v.infected==true} end
 local ch=math.max(lh()+2,math.min(lh()+6,math.floor((cond.y+cond.h-8-y)/math.max(1,#crow))))
 for _,row in ipairs(H.ListView(ui,'condition',crow,cond,y,ch,cond.y+cond.h-4)) do
  line(ui,row[1],cond.x+14,y,(cond.w-28)*.6,P.muted)
  local vw=math.min(width(row[2]),(cond.w-28)*.4)
  local flash=row[3] and anim and (.6+.4*math.sin(t*6)) or 1
  line(ui,row[2],cond.x+cond.w-14-vw,y,(cond.w-28)*.4,row[3] and {red[1]*flash,red[2]*flash,red[3]*flash} or P.text);y=y+ch
 end
 local sk={x=right.x,y=cond.y+cond.h+gap,w=right.w,h=right.y+right.h-(cond.y+cond.h+gap)}
 y=panel(ui,sk,T('HomeSkills','TOP SKILLS'),gold)
 local skills=H.TopSkills(p,8)
 if #skills==0 then line(ui,T('HomeNoSkills','No trained skills yet.'),sk.x+14,y,sk.w-28,P.muted) end
 for _,s in ipairs(H.ListView(ui,'skills',skills,sk,y,lh()+5,sk.y+sk.h-8)) do
  line(ui,s.name,sk.x+14,y,(sk.w-28)*.5,P.text)
  for k=1,10 do
   local on=k<=s.level;local px=sk.x+sk.w*.52+(k-1)*math.floor((sk.w*.48-20)/10)
   ui:drawRect(px,y+3,math.floor((sk.w*.48-20)/10)-3,lh()-6,on and 1 or .25,on and gold[1] or .3,on and gold[2] or .3,on and gold[3] or .3)
  end
  y=y+lh()+5
 end
end
----------------------------------------------------------------------------
-- v0.10.48: "Operations" tab: SURVIVOR.NET contracts (skill points, Mystery
-- Boxes and other rewards) arrive with a future firmware. Locked screen.
----------------------------------------------------------------------------
function H.RenderOperations(ui)
 local t=now();local anim=PDA.Animated()
 local r={x=14,y=76,w=ui.width-28,h=ui.height-90}
 PDA.Panel(ui,r.x,r.y,r.w,r.h,P.edge)
 local lw=math.min(420,math.floor(r.w*.40))
 -- Left: greyed contract board, as the future one will look.
 local list={x=r.x+16,y=r.y+16,w=lw,h=r.h-32}
 panel(ui,list,T('OpsBoard','SURVIVOR.NET CONTRACTS'),P.muted)
 local y=list.y+44;local rewards={'SP','Parcel','XP','Prestige'}
 for i=1,6 do
  local ch=58
  if y+ch>list.y+list.h-10 then break end
  local a=.35+(anim and .12*math.sin(t*1.7+i) or 0)
  ui:drawRect(list.x+12,y,list.w-24,ch-6,.6,P.row[1],P.row[2],P.row[3])
  ui:drawRectBorder(list.x+12,y,list.w-24,ch-6,a*.8,P.muted[1],P.muted[2],P.muted[3])
  icon_(ui,'Lock',list.x+20,y+12,26,P.muted,a+.15)
  ui:drawRect(list.x+56,y+12,(list.w-170)*(.45+.4*((i*37)%10)/10),7,a,P.muted[1],P.muted[2],P.muted[3])
  ui:drawRect(list.x+56,y+28,(list.w-190)*(.3+.3*((i*53)%10)/10),5,a*.7,P.muted[1],P.muted[2],P.muted[3])
  icon_(ui,rewards[(i-1)%#rewards+1],list.x+list.w-56,y+12,26,P.muted,a+.1)
  y=y+ch
 end
 -- Right: locked module with a pulsing uplink.
 local cx=list.x+list.w+(r.x+r.w-(list.x+list.w))/2;local cy=r.y+r.h*.36
 local ring=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_PDA_Ring.png')
 if ring then
  for i=0,2 do
   local k=anim and ((t*.45+i/3)%1) or (i+1)/4;local rr=36+160*k
   ui:drawTextureScaled(ring,cx-rr,cy-rr,rr*2,rr*2,.40*(1-k),P.phosphor[1],P.phosphor[2],P.phosphor[3])
  end
 end
 icon_(ui,'Contract',cx-44,cy-44,88,P.accent,.95)
 icon_(ui,'Lock',cx+26,cy+18,30,P.accent,1)
 local tw=r.x+r.w-(list.x+list.w)-60;local y2=cy+70
 local title=T('ContactsLocked','MODULE NOT INSTALLED')
 local sc=line(ui,title,cx-math.min(width(title,UIFont.Large),tw)/2,y2,tw,P.accent,UIFont.Large)
 y2=y2+lh(UIFont.Large)*sc+12
 for _,ln in ipairs(wrapLines(T('OpsInfo','Accept SURVIVOR.NET jobs from the traders you have unlocked and from survivors who write to you, and earn money, XP and skill points.'),tw)) do
  line(ui,ln,cx-math.min(width(ln),tw)/2,y2,tw,P.muted);y2=y2+lh()+4
 end
 local blink=not anim or math.floor(t*2)%2==0
 local status=T('ContactsFirmware','FIRMWARE 1.0  //  LINK LOCKED')..(blink and ' _' or '')
 line(ui,status,cx-math.min(width(status),tw)/2,y2+14,tw,P.accent)
end
----------------------------------------------------------------------------
-- "Contacts" tab: reserved for a future firmware (multiplayer contacts and
-- messages). Shows a locked, animated "module not installed" screen.
----------------------------------------------------------------------------
function H.RenderContacts(ui)
 local t=now();local anim=PDA.Animated()
 local r={x=14,y=76,w=ui.width-28,h=ui.height-90}
 PDA.Panel(ui,r.x,r.y,r.w,r.h,P.edge)
 local lw=math.min(360,math.floor(r.w*.34))
 -- Left: greyed contact slots, as the future roster will look.
 local list={x=r.x+16,y=r.y+16,w=lw,h=r.h-32}
 panel(ui,list,T('ContactsList','CONTACT LIST'),P.muted)
 local y=list.y+44
 for i=1,7 do
  if y+46>list.y+list.h-10 then break end
  local a=.35+(anim and .15*math.sin(t*2+i) or 0)
  ui:drawRect(list.x+12,y,list.w-24,40,.6,P.row[1],P.row[2],P.row[3])
  ui:drawRect(list.x+20,y+8,24,24,a,P.muted[1],P.muted[2],P.muted[3])
  ui:drawRect(list.x+54,y+10,(list.w-100)*(.45+.3*((i*37)%10)/10),6,a,P.muted[1],P.muted[2],P.muted[3])
  ui:drawRect(list.x+54,y+24,(list.w-120)*(.3+.2*((i*53)%10)/10),5,a*.7,P.muted[1],P.muted[2],P.muted[3])
  y=y+48
 end
 -- Right: locked module screen with a searching signal.
 local cx=list.x+list.w+(r.x+r.w-(list.x+list.w))/2;local cy=r.y+r.h*.40
 local ring=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_PDA_Ring.png')
 if ring then
  for i=0,2 do
   local k=anim and ((t*.5+i/3)%1) or (i+1)/4;local rr=40+150*k
   ui:drawTextureScaled(ring,cx-rr,cy-rr,rr*2,rr*2,.45*(1-k),P.phosphor[1],P.phosphor[2],P.phosphor[3])
  end
 end
 -- Antenna glyph with a padlock.
 local c=P.accent
 ui:drawRect(cx-2,cy-34,4,40,1,c[1],c[2],c[3]);ui:drawRect(cx-16,cy+6,32,4,1,c[1],c[2],c[3])
 for i=1,3 do
  local a=anim and (math.floor(t*2)%4>=i and 1 or .25) or .6
  ui:drawRect(cx-6-i*8,cy-40-i*6,4,4,a,c[1],c[2],c[3]);ui:drawRect(cx+2+i*8,cy-40-i*6,4,4,a,c[1],c[2],c[3])
 end
 Skin.Rounded(ui,cx+14,cy-4,22,18,4,{.30,.22,.06},1);ui:drawRectBorder(cx+18,cy-12,14,10,1,1,.75,.3)
 local tw=r.x+r.w-(list.x+list.w)-60;local y2=cy+70
 local title=T('ContactsLocked','MODULE NOT INSTALLED');local sc=line(ui,title,cx-math.min(width(title,UIFont.Large),tw)/2,y2,tw,P.accent,UIFont.Large)
 y2=y2+lh(UIFont.Large)*sc+12
 for _,ln in ipairs(wrapLines(T('ContactsInfo','Register your multiplayer companions, see who is online and send them messages; survivors who are not players write to you too.'),tw)) do
  line(ui,ln,cx-math.min(width(ln),tw)/2,y2,tw,P.muted);y2=y2+lh()+4
 end
 local blink=not anim or math.floor(t*2)%2==0
 local status=T('ContactsFirmware','FIRMWARE 1.0  //  LINK LOCKED')..(blink and ' _' or '')
 line(ui,status,cx-math.min(width(status),tw)/2,y2+14,tw,P.accent)
end
return H
