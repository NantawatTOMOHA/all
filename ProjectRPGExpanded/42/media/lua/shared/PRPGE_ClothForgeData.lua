-- Survivor PDA 1.0.12 (user): the CLOTHING FORGE of the bank (Bank > FORGE), shared rules for its two tabs.
--   MARROW WEAVING  a piece of clothing of the inventory (any Clothing: worn or carried) is enhanced +1 .. +10 for
--                   money and Evil Marrow (Base.PRPGE_EvilMarrow), with the weapon forge's odds: every try harder and
--                   dearer, a failure one level down, from +5 on a failure can DESTROY the piece; each level raises its
--                   protection (bite, scratch, bullet), its warmth and resistances and its durability; at +5 / +7 / +10
--                   (the first time) a random BONUS of the clothing pool: a little run or combat speed, carry weight,
--                   warmth, rain or wind protection, toughness or guard, active from that level on.
--   BILE STITCHING  Evil Bile (Base.PRPGE_EvilBile) repairs a piece (its condition and its holes) and rerolls its
--                   bonuses, with a chance falling with every choice (like SOUL MENDING).
-- The game does not save a piece's protection values (Clothing.save keeps only dirt, blood, wetness and patches): its
-- own values are kept in its mod data (PRPGE_CB_<stat>) and written again after every load (shared/PRPGE_ClothKeep).
-- The server decides every try (server/PRPGE_BankClothForge.lua); the pages (client/PRPGE_PDAWeave.lua,
-- PRPGE_PDAStitch.lua) only show it.
local FD=require 'PRPGE_ForgeData'
local C={}
C.MAX=10
C.MARROW_ITEM='Base.PRPGE_EvilMarrow'
C.BILE_ITEM='Base.PRPGE_EvilBile'
-- the weapon forge's odds and colours (user: the same rules)
C.SUCCESS=FD.SUCCESS;C.BREAK=FD.BREAK;C.Color=FD.Color;C.Tag=FD.Tag;C.ROMAN=FD.ROMAN
-- what a try costs (the admins scale both: BankWeavePricePercent, BankWeaveMarrowPercent)
C.PRICE={150,300,600,1200,2100,3600,6000,9600,15000,24000}
C.MARROW={2,3,5,8,10,15,20,25,30,40}
-- what the levels give, all together at a level (index = level): the share of what is missing to 100 % protection
-- that is added (bite x .5, scratch x .8, bullet x .4 - bullet only on a piece that has some), warmth / wind / rain
-- x .35 of what is missing (only what the piece has), durability x C.DURA[level]
C.GAIN={.03,.06,.09,.12,.16,.20,.24,.28,.33,.40}
C.DURA={1.03,1.06,1.09,1.13,1.17,1.21,1.26,1.31,1.37,1.43}
C.W={BiteDefense=.5,ScratchDefense=.8,BulletDefense=.4,Insulation=.35,Windresistance=.35,WaterResistance=.35}
C.MAIN={'BiteDefense','ScratchDefense','BulletDefense','Insulation','Windresistance','WaterResistance'}
C.TOP={BiteDefense=100,ScratchDefense=100,BulletDefense=100,Insulation=1,Windresistance=1,WaterResistance=1}
-- the bonuses (user: "just a bit", by the step +5 / +7 / +10): add = the stat + v, mul = the stat x (1 + v); carry works
-- through the survivor's carry weight while the piece is worn
C.PERK_AT={5,7,10}
C.POOL={'swift','nimble','carry','warm','dry','wind','sturdy','guard'}
C.PERKS={
 swift={stat='RunSpeedModifier',mode='add',v={.02,.03,.05},max=1.5},
 nimble={stat='CombatSpeedModifier',mode='add',v={.02,.03,.05},max=1.5},
 carry={carry=true,v={.03,.05,.08}},
 warm={stat='Insulation',mode='add',v={.05,.08,.12},max=1},
 dry={stat='WaterResistance',mode='add',v={.10,.15,.25},max=1},
 wind={stat='Windresistance',mode='add',v={.10,.15,.25},max=1},
 sturdy={stat='ConditionLowerChance',mode='mul',v={.25,.40,.60},int=true},
 guard={stats={'BiteDefense','ScratchDefense'},mode='add',v={3,5,8},max=100},
}
local function q(f) local ok,v=pcall(f);return ok and v or nil end
local function getN(it,m) if not it or not it[m] then return nil end;local ok,v=pcall(function() return it[m](it) end);if ok and type(v)=='number' then return v end;return nil end
local function setN(it,m,v) if it and it[m] and type(v)=='number' then pcall(function() it[m](it,v) end) end end
C.GetNum=getN
-- any piece of clothing (a worn bag is a container, not clothing)
-- Body pieces are Clothing items too but are not clothes (2026-11-05 report: Spongie's Character Customisation
-- muscles / faces, Slop Faces, Tomb's Player Body, Ken's Skin, bath grime, Bodily Functions overlays, the game's
-- own stubble, wounds, bandages, make-up): a MaleBody / FemaleBody category, a body / overlay location, or a
-- hidden script with no name of its own (the name falls back to the type) is not clothing. Cached per type.
C.BODY_LOC={'zeddmg','wound','bandage','makeup','face','muscle','bodydetail','grime','shampoo','overlay','stubble','beard','tattoo','hair'}
C.notCloth={}
local function str(it,m) if not it[m] then return nil end;local ok,v=pcall(function() return it[m](it) end);if ok and v~=nil then return tostring(v) end;return nil end
function C.IsBodyPiece(it)
 local t=str(it,'getFullType') or '';local c=C.notCloth[t];if c~=nil then return c end
 local body=false
 local cat=string.lower(str(it,'getDisplayCategory') or '')
 if string.find(cat,'body',1,true) then body=true end
 if not body then
  local loc=string.lower(str(it,'getBodyLocation') or '');local p=string.find(loc,':',1,true);if p then loc=string.sub(loc,p+1) end
  if string.sub(loc,1,4)=='body' then body=true end
  if not body then for _,k in ipairs(C.BODY_LOC) do if string.find(loc,k,1,true) then body=true;break end end end
 end
 if not body then
  local sc=nil;pcall(function() sc=it:getScriptItem() end)
  local hid=false;if sc and sc.isHidden then pcall(function() hid=sc:isHidden()==true end) end
  if hid then local n=str(it,'getDisplayName') or '';if n=='' or n==t or string.find(n,'.',1,true) then body=true end end
 end
 if t~='' then C.notCloth[t]=body end
 return body
end
function C.IsCloth(it) return it~=nil and instanceof~=nil and instanceof(it,'Clothing')==true and not C.IsBodyPiece(it) end
local function md(it) local ok,m=pcall(function() return it:getModData() end);return ok and type(m)=='table' and m or nil end
function C.Level(it) local m=md(it);return math.max(0,math.min(C.MAX,math.floor(tonumber(m and m.PRPGEWeave) or 0))) end
function C.Perks(it) local m=md(it);return m and type(m.PRPGEWeavePerks)=='table' and m.PRPGEWeavePerks or {} end
-- whether it covers a part of the body (its protection means something)
function C.Covers(it) local ok,l=pcall(function() return it:getCoveredParts() end);return ok and l~=nil and l:size()>0 end
-- the piece's own values, saved once (the first weave): what the levels and the bonuses are worked out from
function C.SaveBase(it,m)
 m=m or md(it);if not m or m.PRPGE_CBase then return end
 for _,s in ipairs(C.MAIN) do m['PRPGE_CB_'..s]=getN(it,'get'..s) end
 m.PRPGE_CB_RunSpeedModifier=getN(it,'getRunSpeedModifier');m.PRPGE_CB_CombatSpeedModifier=getN(it,'getCombatSpeedModifier')
 m.PRPGE_CB_ConditionLowerChance=getN(it,'getConditionLowerChance');m.PRPGE_CB_ConditionMax=getN(it,'getConditionMax')
 m.PRPGE_CName=FD.OwnName and FD.OwnName(it) or FD.Strip(q(function() return it:getName() end) or '')   -- 1.0.12: never a type name
 m.PRPGE_CBase=true
end
-- a main stat at a level (nil when the piece has no such value)
function C.StatAt(m,s,lv)
 local b=tonumber(m['PRPGE_CB_'..s]);if not b then return nil end
 local top=C.TOP[s];local g=C.GAIN[math.max(0,math.min(C.MAX,lv))] or 0
 if lv<=0 then return b end
 if s=='BulletDefense' or s=='Insulation' or s=='Windresistance' or s=='WaterResistance' then if b<=0 then return b end end
 if (s=='BiteDefense' or s=='ScratchDefense') and not m.PRPGE_CCov then return b end
 return math.min(top,b+(top-b)*g*(C.W[s] or 0))
end
function C.CondMaxAt(m,lv) local b=tonumber(m.PRPGE_CB_ConditionMax);if not b then return nil end;if lv<=0 then return b end;return math.max(1,math.min(127,math.floor(b*(C.DURA[lv] or 1)+.5))) end
-- the bonuses a piece has, active ones: {key, step, at}
function C.ActivePerks(it,lv)
 local out={};local have=C.Perks(it);lv=tonumber(lv) or C.Level(it)
 for i,m in ipairs(C.PERK_AT) do local k=have[tostring(m)];if k and C.PERKS[k] and lv>=m then out[#out+1]={key=k,step=i,at=m} end end
 return out
end
function C.PerkStep(lv) for i,m in ipairs(C.PERK_AT) do if m==lv then return i end end;return nil end
-- whether a bonus means something on this piece
function C.PerkFits(it,key)
 local p=C.PERKS[key];if not p then return false end
 if p.carry then return true end
 if p.stats then return C.Covers(it) end
 local v=getN(it,'get'..p.stat);if v==nil then return false end
 if (key=='warm' or key=='dry' or key=='wind') and not C.Covers(it) then return false end
 if key=='sturdy' and v<=0 then return false end
 if p.max and v>=p.max then return false end
 return true
end
function C.RollPerk(it,r,used)
 if not used then used={};for _,k in pairs(C.Perks(it)) do used[k]=true end end
 local list={};for _,k in ipairs(C.POOL) do if not used[k] and C.PerkFits(it,k) then list[#list+1]=k end end
 if #list==0 then return nil end
 return list[math.min(#list,math.floor((tonumber(r) or 0)*#list)+1)]
end
-- how a bonus reads: +3% / +5
function C.PerkText(key,step)
 local p=C.PERKS[key];if not p then return '' end;local v=p.v[step] or 0
 if p.mode=='add' and (p.stats or p.int) then return '+'..math.floor(v) end
 return '+'..math.floor(v*100+.5)..'%'
end
-- the name with its level (Leather Jacket +3)
function C.Name(orig,lv) local s=tostring(orig or '');lv=math.floor(tonumber(lv) or 0);if lv>0 then s=s..' '..C.Tag(math.min(C.MAX,lv)) end;return s end
-- everything the piece should be: its main stats at its level, then its active bonuses, its name
function C.Want(it)
 local m=md(it);if not m then return nil end
 C.SaveBase(it,m);if m.PRPGE_CCov==nil then m.PRPGE_CCov=C.Covers(it) end
 local lv=C.Level(it);local w={}
 for _,s in ipairs(C.MAIN) do w[s]=C.StatAt(m,s,lv) end
 w.RunSpeedModifier=tonumber(m.PRPGE_CB_RunSpeedModifier);w.CombatSpeedModifier=tonumber(m.PRPGE_CB_CombatSpeedModifier)
 w.ConditionLowerChance=tonumber(m.PRPGE_CB_ConditionLowerChance)
 for _,a in ipairs(C.ActivePerks(it,lv)) do
  local p=C.PERKS[a.key];local v=p.v[a.step] or 0
  if p.stats then for _,s in ipairs(p.stats) do if w[s] then w[s]=math.min(p.max or 1e9,w[s]+v) end end
  elseif p.stat and w[p.stat]~=nil then
   if p.mode=='add' then w[p.stat]=w[p.stat]+v else w[p.stat]=w[p.stat]*(1+v) end
   if p.max then w[p.stat]=math.min(p.max,w[p.stat]) end
   if p.int then w[p.stat]=math.floor(w[p.stat]+.5) end
  end
 end
 w.ConditionMax=C.CondMaxAt(m,lv)
 if FD.TypeLike and FD.TypeLike(m.PRPGE_CName,it) then m.PRPGE_CName=FD.OwnName(it) end   -- 1.0.12: a piece named after its type
 w.name=C.Name(m.PRPGE_CName,lv)
 return w,m,lv
end
local function off(a,b) return a and b and math.abs(a-b)>.0005*math.max(1,math.abs(b)) end
-- whether a piece's stats or name are not what its levels give (after a load, or reset by something else)
function C.Needs(it)
 if not it then return false end
 local m0=md(it);if not (m0 and m0.PRPGE_CBase) then return C.Level(it)>0 end   -- never woven: nothing to keep
 local w,m=C.Want(it);if not w then return false end
 for k,v in pairs(w) do
  if k=='name' then local n=q(function() return it:getName() end);if v~='' and n~=v then return true end
  elseif k=='ConditionMax' then if off(getN(it,'getConditionMax'),v) then return true end
  elseif type(v)=='number' and off(getN(it,'get'..k),v) then return true end
 end
 return false
end
-- writes the piece's stats (both sides; the condition kept within its most - a load may have cut it to the script's)
function C.Apply(it)
 local w,m,lv=C.Want(it);if not w then return false end
 for k,v in pairs(w) do
  if k=='ConditionMax' then
   setN(it,'setConditionMax',math.floor(v))
   local c=getN(it,'getCondition');local saved=tonumber(m.PRPGE_CCond)
   if saved and c and saved>c and saved<=v then setN(it,'setCondition',math.floor(saved)) elseif c and c>v then setN(it,'setCondition',math.floor(v)) end
  elseif k~='name' and type(v)=='number' then setN(it,'set'..k,v) end
 end
 m.PRPGE_CCond=getN(it,'getCondition')
 if lv>0 and w.name and w.name~='' then pcall(function() it:setName(w.name);it:setCustomName(true) end)
 elseif lv<=0 and m.PRPGE_CName and m.PRPGE_CName~='' then pcall(function() it:setName(m.PRPGE_CName) end) end
 return true
end
-- the carry weight of a survivor's worn pieces: x (1 + their 'carry' bonuses), read at most every 2 s per survivor
local cache={}
function C.CarryMul(p)
 if not p then return 1 end
 local t=getTimestampMs and getTimestampMs() or 0;local e=cache[p]
 if e and t-e.at<2000 and t>=e.at then return e.v end
 local v=1
 pcall(function()
  local wi=p:getWornItems();if not wi then return end
  for i=0,wi:size()-1 do local it=wi:get(i);it=it and it.getItem and it:getItem() or it
   if C.IsCloth(it) then local m=md(it);if m and type(m.PRPGEWeavePerks)=='table' then
    for _,a in ipairs(C.ActivePerks(it)) do if a.key=='carry' then v=v+(C.PERKS.carry.v[a.step] or 0) end end
   end end
  end
 end)
 cache[p]={at=t,v=v};return v
end
function C.ForgetCarry(p) if p then cache[p]=nil else cache={} end end
----------------------------------------------------------------------------
-- BILE STITCHING: repair (condition and holes) and bonus rerolls, a chance falling with every choice
----------------------------------------------------------------------------
C.REPAIR_BILE={1,1,2,2,3,4,5,6,8,10,12}
C.REPAIR_PRICE={60,90,150,250,400,600,900,1300,1800,2500,3500}
C.BASE_OK={.95,.94,.93,.91,.89,.86,.83,.80,.76,.72,.68}
C.REROLL_BILE={4,7,12}
C.REROLL_PRICE={1000,2800,7000}
C.REROLL_RISK={.10,.15,.22}
C.REPAIR_RISK=.04
C.MIN_OK=.10
function C.Holes(it) local n=getN(it,'getHolesNumber');return n and math.floor(n) or 0 end
function C.Worn(it)
 local c,mx=getN(it,'getCondition'),getN(it,'getConditionMax')
 return (c and mx and c<mx) or C.Holes(it)>0
end
function C.Quote(lv,repair,steps,pp,bp)
 lv=math.max(0,math.min(C.MAX,math.floor(tonumber(lv) or 0)));pp=(tonumber(pp) or 100)/100;bp=(tonumber(bp) or 100)/100
 local price,bile,risk,n=0,0,0,0
 if repair then price=price+C.REPAIR_PRICE[lv+1];bile=bile+C.REPAIR_BILE[lv+1];n=n+1 end
 for _,s in ipairs(steps or {}) do s=math.floor(tonumber(s) or 0)
  if C.REROLL_BILE[s] then price=price+C.REROLL_PRICE[s];bile=bile+C.REROLL_BILE[s];risk=risk+C.REROLL_RISK[s];n=n+1 end
 end
 if repair and n>1 then risk=risk+C.REPAIR_RISK end
 local ok=math.max(C.MIN_OK,C.BASE_OK[lv+1]-risk);if n==0 then ok=0 end
 return {price=math.floor(price*pp+.5),bile=math.floor(bile*bp+.5),ok=ok,n=n}
end
-- the piece's three bonus slots: {at, step, key, on, alt = other bonuses it could get}
function C.Slots(it)
 local have=C.Perks(it);local lv=C.Level(it);local out={}
 for i,m in ipairs(C.PERK_AT) do
  local k=have[tostring(m)];if k and not C.PERKS[k] then k=nil end
  local alt=0
  if k then local used={};for _,v in pairs(have) do used[v]=true end
   for _,c in ipairs(C.POOL) do if not used[c] and C.PerkFits(it,c) then alt=alt+1 end end end
  out[i]={at=m,step=i,key=k,on=lv>=m,alt=alt}
 end
 return out
end
-- the build-ups the pages play (seconds; the server waits for them before it changes the piece)
function C.WeaveDur(tgt) return 2.4+.18*(tonumber(tgt) or 1) end
function C.StitchDur(n) return 2.2+.35*math.max(1,tonumber(n) or 1) end
PRPGE_ClothForgeData=C
return C
