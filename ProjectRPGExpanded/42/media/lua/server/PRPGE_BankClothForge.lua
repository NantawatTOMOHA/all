-- Survivor PDA 1.0.12 (user): the CLOTHING FORGE of the bank, decided on the server (single player: the same code on the
-- player's game), the two clothing tabs of the FORGE:
--   S.ACT.Weave  {id}                    MARROW WEAVING: a piece of clothing of the main inventory (worn or carried)
--                one level up for money and Evil Marrow (shared/PRPGE_ClothForgeData: the weapon forge's odds);
--                success +1 (a random bonus the first time it reaches +5 / +7 / +10), a failure -1, from +5 a failure
--                can destroy it (BankForgeBreak, the forge's own switch)
--   S.ACT.Stitch {id, repair, slots}     BILE STITCHING: repair (condition and holes) and / or bonus rerolls for money
--                and Evil Bile, with a chance; a failure loses all paid and changes nothing
-- Both are paid and decided at once and applied once the PDA's build-up has played (a.wpend / a.spend, settled by
-- X.Tick on PRPGE_Tick 'ClothPending'); the owner's game gets the piece as the server has it (ClothItem).
if isClient and isClient() then return {} end
local S=require 'PRPGE_BankServer'
local C=require 'PRPGE_ClothForgeData'
local X={}
local function cfg(key,default) local ok,v=pcall(function() return require('PRPGE_Settings').Get(key) end);if ok and v~=nil then return v end;return default end
local function num(key,default,lo,hi) local v=tonumber(cfg(key,default));if not v or v~=v then v=default end;return math.max(lo,math.min(hi,v)) end
function X.On() return cfg('BankForgeEnabled',true)~=false and cfg('BankClothForgeEnabled',true)~=false end
function X.CanBreak() return cfg('BankForgeBreak',true)~=false end
function X.Price(lv) return math.floor((C.PRICE[lv] or 0)*num('BankWeavePricePercent',100,0,1000)/100+.5) end
function X.Marrow(lv) return math.floor((C.MARROW[lv] or 0)*num('BankWeaveMarrowPercent',100,0,1000)/100+.5) end
function X.StitchPct() return num('BankStitchPricePercent',100,0,1000),num('BankStitchBilePercent',100,0,1000) end
local function hours() local ok,h=pcall(function() return getGameTime():getWorldAgeHours() end);return ok and tonumber(h) or 0 end
local function log(a,k,amount,x)
 a.log=type(a.log)=='table' and a.log or {}
 table.insert(a.log,1,{k=k,a=math.floor(amount),h=hours(),x=x})
 local BD=require 'PRPGE_BankData';while #a.log>(BD.LOG or 24) do table.remove(a.log) end
end
local function safe(fn) return pcall(fn) end
function X.Now() return getTimestampMs and getTimestampMs() or 0 end
----------------------------------------------------------------------------
-- the piece by its id (main inventory: worn pieces are in it too), the materials carried
----------------------------------------------------------------------------
function X.Find(p,id)
 id=tonumber(id);local inv=p and p.getInventory and p:getInventory();if not (inv and id) then return nil end
 local items=inv:getItems();if not items then return nil end
 for i=0,items:size()-1 do local it=items:get(i);if it and it.getID and it:getID()==id then return it end end
 return nil
end
function X.Count(inv,ft)
 local items=inv and inv:getItems();if not items then return 0 end
 local n=0;for i=0,items:size()-1 do local it=items:get(i);if it and it.getFullType and it:getFullType()==ft then n=n+1 end end
 return n
end
local function take(inv,ft,n)
 if n<=0 then return true end
 local items=inv:getItems();local list={}
 for i=0,items:size()-1 do local it=items:get(i);if #list<n and it and it.getFullType and it:getFullType()==ft then list[#list+1]=it end end
 if #list<n then return false end
 for _,it in ipairs(list) do safe(function() inv:Remove(it) end);if sendRemoveItemFromContainer then safe(function() sendRemoveItemFromContainer(inv,it) end) end end
 return true
end
X.Take=take
----------------------------------------------------------------------------
-- the owner's game gets the piece as the server has it (its levels, bonuses and own values in the mod data)
----------------------------------------------------------------------------
X.KEYS={'PRPGEWeave','PRPGEWeavePerks','PRPGE_CBase','PRPGE_CName','PRPGE_CCov','PRPGE_CCond','PRPGE_CB_RunSpeedModifier','PRPGE_CB_CombatSpeedModifier',
 'PRPGE_CB_ConditionLowerChance','PRPGE_CB_ConditionMax'}
for _,s in ipairs(C.MAIN) do X.KEYS[#X.KEYS+1]='PRPGE_CB_'..s end
function X.Sync(p,item,gone)
 if not p or not item then return end
 if isServer and isServer() and not gone then
  if syncItemFields then safe(function() syncItemFields(p,item) end) end
  if syncItemModData then safe(function() syncItemModData(p,item) end) end
 end
 if not (isServer and isServer()) or not sendServerCommand then return end
 local m=item:getModData() or {};local d={}
 for _,k in ipairs(X.KEYS) do if m[k]~=nil then d[k]=m[k] end end
 safe(function() sendServerCommand(p,S.MODULE,'ClothItem',{itemId=item:getID(),md=d,gone=gone or nil}) end)
end
local function destroy(p,item)
 local inv=p:getInventory()
 safe(function() if item.isWorn and item:isWorn() then p:removeWornItem(item) end end)
 safe(function() inv:Remove(item) end)
 if sendRemoveItemFromContainer then safe(function() sendRemoveItemFromContainer(inv,item) end) end
 if triggerEvent then safe(function() triggerEvent('OnClothingUpdated',p) end) end
 C.ForgetCarry(p)
end
X.Destroy=destroy
----------------------------------------------------------------------------
-- MARROW WEAVING: one try
----------------------------------------------------------------------------
function X.WeaveWait(tgt) return math.floor(C.WeaveDur(tgt)*1000)-150 end
function X.StitchWait(n) return math.floor(C.StitchDur(n)*1000)-150 end
X.busy=true   -- tries may wait in saved accounts: the first passes look
function S.ACT.Weave(p,a,args)
 if not X.On() then return 'BankWeaveOff' end
 if a.wpend then X.Settle(p,a,true) end;if a.spend then X.SettleStitch(p,a,true) end
 local item=X.Find(p,args.id);if not item or not C.IsCloth(item) then return 'BankWeaveNoItem' end
 local cur=C.Level(item);if cur>=C.MAX then return 'BankForgeMax' end
 local tgt=cur+1;local price,marrow=X.Price(tgt),X.Marrow(tgt)
 if a.bal<price then return 'BankNoFunds' end
 local inv=p:getInventory();if X.Count(inv,C.MARROW_ITEM)<marrow then return 'BankWeaveNoMarrow' end
 if not take(inv,C.MARROW_ITEM,marrow) then return 'BankWeaveNoMarrow' end
 a.bal=a.bal-price
 local roll=S.Rand(100000)/100000;local ps=C.SUCCESS[tgt] or 0;local pb=X.CanBreak() and (C.BREAK[tgt] or 0) or 0
 local res,to
 if roll<ps then res='success';to=tgt elseif roll<ps+pb then res='break';to=-1 else res='fail';to=math.max(0,cur-1) end
 local perk=nil
 if res=='success' and C.PerkStep(to) and C.Perks(item)[tostring(to)]==nil then perk=C.RollPerk(item,S.Rand(100000)/100000) end
 local m=item:getModData();local name=(m.PRPGE_CName and m.PRPGE_CName~='') and m.PRPGE_CName or (require('PRPGE_ForgeData').Strip(item:getName() or ''))
 a.wpend={id=tonumber(args.id),res=res,to=to,perk=perk,at=X.Now()+X.WeaveWait(tgt)};X.busy=true
 log(a,'weave',-price,res)
 return nil,{res=res,from=cur,to=to,id=tonumber(args.id),name=name,item=item:getFullType(),price=price,marrow=marrow,perk=perk}
end
function X.Settle(p,a,force)
 local f=type(a)=='table' and a.wpend;if type(f)~='table' then return false end
 if not force and X.Now()<(tonumber(f.at) or 0) then return false end
 a.wpend=nil
 local item=X.Find(p,f.id)
 if not item then   -- not carried right now: it waits (10 minutes at most)
  f.drop=tonumber(f.drop) or (X.Now()+600000);if X.Now()<f.drop then a.wpend=f;f.at=X.Now()+2000;X.busy=true end
  return false
 end
 if f.res=='break' then X.Sync(p,item,true);destroy(p,item);return true end
 local m=item:getModData();C.SaveBase(item,m);m.PRPGEWeave=f.to
 if f.perk and C.PerkStep(f.to) then m.PRPGEWeavePerks=type(m.PRPGEWeavePerks)=='table' and m.PRPGEWeavePerks or {};if m.PRPGEWeavePerks[tostring(f.to)]==nil then m.PRPGEWeavePerks[tostring(f.to)]=f.perk end end
 C.Apply(item);C.ForgetCarry(p);X.Sync(p,item)
 return true
end
----------------------------------------------------------------------------
-- BILE STITCHING: repair and rerolls
----------------------------------------------------------------------------
function S.ACT.Stitch(p,a,args)
 if not X.On() then return 'BankWeaveOff' end
 if a.spend then X.SettleStitch(p,a,true) end;if a.wpend then X.Settle(p,a,true) end
 local item=X.Find(p,args.id);if not item or not C.IsCloth(item) then return 'BankWeaveNoItem' end
 local lv=C.Level(item);local repair=args.repair==true and C.Worn(item)
 local slots=C.Slots(item);local want={};local steps={}
 for _,s in ipairs(type(args.slots)=='table' and args.slots or {}) do
  local at=math.floor(tonumber(s) or 0)
  for _,sl in ipairs(slots) do if sl.at==at and sl.key and sl.alt>0 and not want[at] then want[at]=sl;steps[#steps+1]=sl.step end end
 end
 if not repair and #steps==0 then return 'BankMendNothing' end
 local pp,bp=X.StitchPct();local q=C.Quote(lv,repair,steps,pp,bp)
 if a.bal<q.price then return 'BankNoFunds' end
 local inv=p:getInventory();if X.Count(inv,C.BILE_ITEM)<q.bile then return 'BankStitchNoBile' end
 if not take(inv,C.BILE_ITEM,q.bile) then return 'BankStitchNoBile' end
 a.bal=a.bal-q.price
 local res=(S.Rand(100000)/100000<q.ok) and 'success' or 'fail'
 local new,old=nil,{}
 for at,sl in pairs(want) do old[tostring(at)]=sl.key end
 if res=='success' and #steps>0 then
  new={};local used={};for _,v in pairs(C.Perks(item)) do used[v]=true end
  for _,at in ipairs(C.PERK_AT) do if want[at] then local k=C.RollPerk(item,S.Rand(100000)/100000,used);if k then new[tostring(at)]=k;used[k]=true end end end
 end
 a.spend={id=tonumber(args.id),res=res,repair=repair,new=new,at=X.Now()+X.StitchWait(q.n)};X.busy=true
 log(a,'stitch',-q.price,res)
 local m=item:getModData();local name=(m.PRPGE_CName and m.PRPGE_CName~='') and m.PRPGE_CName or (require('PRPGE_ForgeData').Strip(item:getName() or ''))
 return nil,{res=res,id=tonumber(args.id),name=name,item=item:getFullType(),price=q.price,bile=q.bile,ok=q.ok,repair=repair,new=new,old=old,n=q.n}
end
function X.SettleStitch(p,a,force)
 local m0=type(a)=='table' and a.spend;if type(m0)~='table' then return false end
 if not force and X.Now()<(tonumber(m0.at) or 0) then return false end
 a.spend=nil
 if m0.res~='success' then return true end
 local item=X.Find(p,m0.id)
 if not item then m0.drop=tonumber(m0.drop) or (X.Now()+600000);if X.Now()<m0.drop then a.spend=m0;m0.at=X.Now()+2000;X.busy=true end;return false end
 local m=item:getModData();C.SaveBase(item,m)
 if type(m0.new)=='table' then
  m.PRPGEWeavePerks=type(m.PRPGEWeavePerks)=='table' and m.PRPGEWeavePerks or {}
  for at,k in pairs(m0.new) do if C.PERKS[k] then m.PRPGEWeavePerks[at]=k end end
 end
 if m0.repair then
  -- every hole closed, the patches off (the piece is whole again), its condition to its most
  pcall(function() local v=item:getVisual();if v and BloodBodyPartType then for i=0,BloodBodyPartType.MAX:index()-1 do local part=BloodBodyPartType.FromIndex(i);if v:getHole(part)>0 then v:removeHole(i) end end end end)
  pcall(function() item:removeAllPatches() end)
 end
 C.Apply(item)
 if m0.repair then local cm=C.GetNum(item,'getConditionMax');if cm then pcall(function() item:setCondition(math.floor(cm)) end);m.PRPGE_CCond=math.floor(cm) end end
 C.ForgetCarry(p);X.Sync(p,item)
 if m0.repair and triggerEvent then pcall(function() triggerEvent('OnClothingUpdated',p) end) end
 return true
end
----------------------------------------------------------------------------
-- the tries that wait, a few times a second (nothing waits: nothing done)
----------------------------------------------------------------------------
function X.Tick()
 if not X.busy then return end
 if isClient and isClient() then return end
 local d=S.Data();local users=d.users or {};local any=false
 local function look(p) local ok,u=pcall(function() return p:getUsername() end);local a=ok and users[tostring(u)]
  if type(a)~='table' then return end
  if a.wpend then pcall(X.Settle,p,a) end
  if a.spend then pcall(X.SettleStitch,p,a) end
  if a.wpend or a.spend then any=true end
 end
 if isServer and isServer() then local ops=getOnlinePlayers and getOnlinePlayers();if ops then for i=0,ops:size()-1 do look(ops:get(i)) end end
 elseif getSpecificPlayer then for i=0,3 do local p=getSpecificPlayer(i);if p then look(p) end end end
 if not any then for _,a in pairs(users) do if type(a)=='table' and (a.wpend or a.spend) then any=true;break end end end
 X.busy=any
end
do local okT,Tick=pcall(require,'PRPGE_Tick');if okT and type(Tick)=='table' and Tick.Add then Tick.Add(function() X.Tick() end,10,'ClothPending') end end
-- what the page gets: the clothing forge's settings
local snapshot=S.Snapshot
function S.Snapshot(p,...)
 local out=snapshot(p,...)
 if type(out)=='table' then local sp,sb=X.StitchPct();out.cloth={on=X.On(),pp=num('BankWeavePricePercent',100,0,1000),mp=num('BankWeaveMarrowPercent',100,0,1000),sp=sp,sb=sb,brk=X.CanBreak()} end
 return out
end
PRPGE_BankClothForge=X
return X
