-- Survivor PDA 1.0.12: the FORGE of the SURVIVOR.NET bank, decided on the server (single player: the same code on the
-- player's game). Added to PRPGE_BankServer's commands (S.ACT.Forge) and to what the bank page gets (S.Snapshot):
-- a weapon of the main inventory (by its id) is tried one forge level up for money from the account and Zombie Blood
-- (shared/PRPGE_ForgeData: odds, costs, bonus); success = one level up, a failure one level down, from V a failure
-- can destroy the weapon (it leaves the hands and the inventory). The weapon's stats are written from its saved base
-- stats x the RPG +level x the forge level (the same base fields as the RPG enhancement), and the owner's client gets
-- the same absolute snapshot the RPG enhancement sends (EnhanceItemSnapshot). The RPG enhancement and the soul
-- infusion keep the forge level (their own stat write is followed by the forge's).
if isClient and isClient() then return {} end
local S=require 'PRPGE_BankServer'
local FD=require 'PRPGE_ForgeData'
local X={}
local function cfg(key,default) local ok,v=pcall(function() return require('PRPGE_Settings').Get(key) end);if ok and v~=nil then return v end;return default end
local function num(key,default,lo,hi) local v=tonumber(cfg(key,default));if not v or v~=v then v=default end;return math.max(lo,math.min(hi,v)) end
function X.On() return cfg('BankForgeEnabled',true)~=false end
function X.CanBreak() return cfg('BankForgeBreak',true)~=false end
function X.Price(lv) return math.floor((FD.PRICE[lv] or 0)*num('BankForgePricePercent',100,0,1000)/100+.5) end
function X.Blood(lv) return math.floor((FD.BLOOD[lv] or 0)*num('BankForgeBloodPercent',100,0,1000)/100+.5) end
local function hours() local ok,h=pcall(function() return getGameTime():getWorldAgeHours() end);return ok and tonumber(h) or 0 end
local function log(a,k,amount,x)
 a.log=type(a.log)=='table' and a.log or {}
 table.insert(a.log,1,{k=k,a=math.floor(amount),h=hours(),x=x})
 local BD=require 'PRPGE_BankData';while #a.log>(BD.LOG or 24) do table.remove(a.log) end
end
local function safe(fn) local ok,r=pcall(fn);return ok,r end
----------------------------------------------------------------------------
-- the inventory: the weapon by its id, the Zombie Blood
----------------------------------------------------------------------------
function X.Find(p,id)
 id=tonumber(id);local inv=p and p.getInventory and p:getInventory();if not (inv and id) then return nil end
 local items=inv:getItems();if not items then return nil end
 for i=0,items:size()-1 do local it=items:get(i);if it and it.getID and it:getID()==id then return it end end
 return nil
end
function X.FindAny(p,id)
 local it=X.Find(p,id);if it then return it end
 local ok,PD=pcall(require,'PRPGE_PlayerTradeData');if not (ok and type(PD)=='table' and PD.Index) then return nil end
 local by=PD.Index(p);return by[tonumber(id)]
end
X.busy=true   -- tries may wait in saved accounts: the first passes look
function X.BloodCount(inv)
 local items=inv and inv:getItems();if not items then return 0 end
 local n=0;for i=0,items:size()-1 do local it=items:get(i);if it and it.getFullType and it:getFullType()==FD.BLOOD_ITEM then n=n+1 end end
 return n
end
local function takeBlood(inv,n)
 local items=inv:getItems();local list={}
 for i=0,items:size()-1 do local it=items:get(i);if #list<n and it and it.getFullType and it:getFullType()==FD.BLOOD_ITEM then list[#list+1]=it end end
 if #list<n then return false end
 for _,it in ipairs(list) do safe(function() inv:Remove(it) end);if sendRemoveItemFromContainer then safe(function() sendRemoveItemFromContainer(inv,it) end) end end
 return true
end
----------------------------------------------------------------------------
-- the stats: base (saved once, the RPG enhancement's own fields) x the RPG +level x the forge level
----------------------------------------------------------------------------
local getNum=FD.GetNum
function X.Apply(item) return FD.Apply(item) end
-- the owner's client gets the weapon as the server has it (multiplayer; the same snapshot as the RPG enhancement)
function X.Sync(p,item)
 if not p or not item then return end
 -- (review) B42's item syncs are GLOBAL functions (the player methods asked before do not exist: nothing was sent)
 -- 1.0.12 (GaelGunStore report: forged pistols could not be racked any more): the game's syncs carry the WHOLE gun -
 -- SyncHandWeaponFieldsPacket sets ammo count, chambered round, magazine in, clip size, spent rounds, jam and the parts,
 -- SyncItemFieldsPacket the ammo count, SyncItemModDataPacket every mod data key - from the server's copy. Gun mods
 -- that keep magazines and rounds on the survivor's game (GaelGunStore MagSync / DynamicAmmo) were reset to the
 -- server's old state: no round chambered, no magazine. A gun's forge result reaches its owner through the snapshot
 -- and ForgeItem below (stats, name, condition, level, bonuses, bases) - never a whole-gun sync.
 if isServer and isServer() and not FD.IsGun(item) then
  if syncHandWeaponFields then safe(function() syncHandWeaponFields(p,item) end) end
  if syncItemFields then safe(function() syncItemFields(p,item) end) end
  if syncItemModData then safe(function() syncItemModData(p,item) end) end
 end
 if not (isServer and isServer()) or not sendServerCommand then return end
 local md=item:getModData() or {}
 local snap={itemId=item:getID(),fullType=item:getFullType(),level=tonumber(md.RPGEnhanceLevel) or 0,name=item.getName and item:getName() or nil,
  originalName=md.RPGOriginalName,baseSaved=md.RPGEnhanceBaseSaved==true,minDamage=getNum(item,'getMinDamage'),maxDamage=getNum(item,'getMaxDamage'),
  conditionMax=getNum(item,'getConditionMax'),condition=getNum(item,'getCondition'),maxRange=getNum(item,'getMaxRange'),weaponLength=getNum(item,'getWeaponLength'),
  maxHitCount=getNum(item,'getMaxHitCount'),sharpness=getNum(item,'getSharpness') or getNum(item,'getSharpnessMod'),headCondition=getNum(item,'getHeadCondition')}
 for _,f in ipairs({'RPG_BaseMinDamage','RPG_BaseMaxDamage','RPG_BaseConditionMax','RPG_BaseMaxRange','RPG_BaseWeaponLength','RPG_BaseMaxHitCount','RPG_BaseSharpness','RPG_BaseHeadCondition'}) do
  if type(md[f])=='number' then snap[f]=md[f] end
 end
 safe(function() sendServerCommand(p,'RPGSkillTree','EnhanceItemSnapshot',snap) end)
 local fi={itemId=item:getID(),forge=tonumber(md.PRPGEForge) or 0,perks=type(md.PRPGEForgePerks)=='table' and md.PRPGEForgePerks or nil,base={},
  duraF=tonumber(md.PRPGE_DuraF),cond=tonumber(md.PRPGE_Cond),fix=md.PRPGE_BaseFix,bmax=tonumber(md.RPG_BaseMaxDamage)}   -- (review) the client scales nothing twice
 for _,k in ipairs(FD.PERK_ORDER) do local f='PRPGE_B_'..FD.PERKS[k].stat;if type(md[f])=='number' then fi.base[f]=md[f] end end
 fi.sb={RPG_BaseMinDamage=tonumber(md.RPG_BaseMinDamage),RPG_BaseMaxRange=tonumber(md.RPG_BaseMaxRange),RPG_BaseMaxHitCount=tonumber(md.RPG_BaseMaxHitCount)}   -- (gun mods) the bases the server keeps
 safe(function() sendServerCommand(p,S.MODULE,'ForgeItem',fi) end)   -- the forge level, its firearm bonuses: the owner's game applies them at once
end
----------------------------------------------------------------------------
-- one try
----------------------------------------------------------------------------
local function destroy(p,item)
 local inv=p:getInventory()
 if p.getPrimaryHandItem and p:getPrimaryHandItem()==item then safe(function() p:setPrimaryHandItem(nil) end) end
 if p.getSecondaryHandItem and p:getSecondaryHandItem()==item then safe(function() p:setSecondaryHandItem(nil) end) end
 if p.removeFromHands then safe(function() p:removeFromHands(item) end) end
 safe(function() inv:Remove(item) end)
 if sendRemoveItemFromContainer then safe(function() sendRemoveItemFromContainer(inv,item) end) end
end
function S.ACT.Forge(p,a,args)
 if not X.On() then return 'BankForgeOff' end
 if a.mpend and PRPGE_BankSoulMend and PRPGE_BankSoulMend.Settle then PRPGE_BankSoulMend.Settle(p,a,true) end   -- a soul mend first
 if a.fpend then X.Settle(p,a,true) end   -- an earlier try first
 X.Late(p,a)
 local item=X.Find(p,args.id);if not item or not FD.IsWeapon(item) then return 'BankForgeNoItem' end
 local md=item:getModData();local cur=math.max(0,math.floor(tonumber(md.PRPGEForge) or 0))
 if cur>=FD.MAX then return 'BankForgeMax' end
 local tgt=cur+1;local price,blood=X.Price(tgt),X.Blood(tgt)
 if a.bal<price then return 'BankNoFunds' end
 local inv=p:getInventory();if X.BloodCount(inv)<blood then return 'BankForgeNoBlood' end
 if blood>0 and not takeBlood(inv,blood) then return 'BankForgeNoBlood' end
 a.bal=a.bal-price
 local roll=S.Rand(100000)/100000;local ps=FD.SUCCESS[tgt] or 0;local pb=X.CanBreak() and (FD.BREAK[tgt] or 0) or 0
 local res,to
 if roll<ps then res='success';to=tgt
 elseif roll<ps+pb then res='break';to=-1
 else res='fail';to=math.max(0,cur-1) end
 local name=FD.Strip(type(md.RPGOriginalName)=='string' and md.RPGOriginalName~='' and md.RPGOriginalName or (item.getName and item:getName()) or '');local ft=item:getFullType()
 -- a firearm reaching +5 / +7 / +10 for the first time: its random bonus (rolled now, given with the result)
 local perk=nil
 if res=='success' and FD.PerkStep(to) and FD.Perks(item)[tostring(to)]==nil then perk=FD.RollPerk(item,S.Rand(100000)/100000) end
 -- user: the weapon changes when the PDA's build-up has played (its level, stats, name, colour, a destroyed weapon
 -- leaving): the try is decided and paid now and applied after X.Wait (kept in the account, so nothing is lost)
 a.fpend={id=tonumber(args.id),res=res,to=to,perk=perk,at=X.Now()+X.Wait(tgt)};X.busy=true
 log(a,'forge',-price,res)
 return nil,{res=res,from=cur,to=to,id=tonumber(args.id),name=name,item=ft,price=price,blood=blood,perk=perk}
end
-- the build-up the PDA plays (client/PRPGE_PDAForge: 2.4 + .18 x level seconds), a little less: the result is there when
-- the page shows it
function X.Wait(tgt) return math.floor((2.4+.18*(tonumber(tgt) or 1))*1000)-150 end
function X.Now() return getTimestampMs and getTimestampMs() or 0 end
-- a try that waits: applied once its time came (force: now - another try, tests)
function X.Settle(p,a,force)
 local f=type(a)=='table' and a.fpend;if type(f)~='table' then return false end
 if not force and X.Now()<(tonumber(f.at) or 0) then return false end
 a.fpend=nil
 local item=X.FindAny(p,f.id)
 if not item then
  a.flate=type(a.flate)=='table' and a.flate or {};local n=0;for _ in pairs(a.flate) do n=n+1 end
  if n<20 then a.flate[tostring(f.id)]=f end;X.busy=true;return false
 end
 if f.res=='break' then destroy(p,item);return true end
 local md=item:getModData();md.PRPGEForge=f.to
 if f.perk and FD.PerkStep(f.to) then md.PRPGEForgePerks=type(md.PRPGEForgePerks)=='table' and md.PRPGEForgePerks or {};if md.PRPGEForgePerks[tostring(f.to)]==nil then md.PRPGEForgePerks[tostring(f.to)]=f.perk end end
 X.Apply(item);X.Sync(p,item)
 return true
end
-- tries that waited for their weapon: applied as soon as it is carried again (f.id kept as the key)
function X.Late(p,a)
 local l=type(a)=='table' and a.flate;if type(l)~='table' then return false end
 local ids={};for k in pairs(l) do ids[#ids+1]=k end
 if #ids==0 then a.flate=nil;return false end
 local ok,PD=pcall(require,'PRPGE_PlayerTradeData');local by=ok and type(PD)=='table' and PD.Index and PD.Index(p) or {}
 for _,k in ipairs(ids) do local f=l[k];if by[tonumber(k)] then l[k]=nil;a.fpend=f;f.at=0;X.Settle(p,a,true) end end
 local left=false;for _ in pairs(l) do left=true end;if not left then a.flate=nil end
 return true
end
-- the server (or single player) looks at the tries that wait, a few times a second; a survivor who left gets it when back
-- (nothing waits: nothing done - X.busy is set by every new try and kept while one waits)
X.lateAt=0
function X.Tick()
 if not X.busy then return end
 local d=S.Data();local users=d.users or {};local any=false;local t=X.Now();local late=t-X.lateAt>=2000
 if late then X.lateAt=t end
 local function look(p) local ok,u=pcall(function() return p:getUsername() end);local a=ok and users[tostring(u)]
  if type(a)~='table' then return end
  if a.fpend then pcall(X.Settle,p,a) end
  if a.flate and late then pcall(X.Late,p,a) end
  if a.fpend or a.flate or a.mpend then any=true end
 end
 if isServer and isServer() then local ops=getOnlinePlayers and getOnlinePlayers();if ops then for i=0,ops:size()-1 do look(ops:get(i)) end end
 elseif getSpecificPlayer then for i=0,3 do local p=getSpecificPlayer(i);if p then look(p) end end end
 -- an offline survivor's try waits in the account: look again now and then (the next login settles it)
 if not any then for _,a in pairs(users) do if type(a)=='table' and (a.fpend or a.flate or a.mpend) then any=true;break end end end
 X.busy=any
end
do local okT,Tick=pcall(require,'PRPGE_Tick');if okT and type(Tick)=='table' and Tick.Add then Tick.Add(function() X.Tick() end,10,'ForgePending') end end
-- what the page gets: the forge settings
local snapshot=S.Snapshot
function S.Snapshot(p,...)
 local out=snapshot(p,...)
 if type(out)=='table' then out.forge={on=X.On(),pp=num('BankForgePricePercent',100,0,1000),bp=num('BankForgeBloodPercent',100,0,1000),brk=X.CanBreak()} end
 return out
end
-- the RPG enhancement and the soul infusion write the stats themselves: the forge level is kept and written again
-- (the soul infusion of a melee weapon makes a new item: the forge level goes to it)
do
 local ok,E=pcall(require,'RPG_Server_WeaponEnhance')
 if ok and type(E)=='table' and not E._PRPGE_FORGE then
  E._PRPGE_FORGE=true
  local function wrap(name)
   local f=E[name];if type(f)~='function' then return end
   E[name]=function(p,args,...)
    if X.ONLY_FORGE then return end   -- 1.0.12 (user): Blood Imbuement and Soul Imbuement are gone - only the forge upgrades weapons
    local id=type(args)=='table' and tonumber(args.itemId);local it=p and id and X.Find(p,id)
    local fl=it and tonumber(it:getModData().PRPGEForge) or 0;local ft=it and it:getFullType()
    local before={};if fl>0 then local items=p:getInventory():getItems();for i=0,items:size()-1 do local x=items:get(i);if x and x.getFullType and x:getFullType()==ft then before[x:getID()]=true end end end
    local r=f(p,args,...)
    if fl>0 then
     local target=X.Find(p,id)
     if not target then local items=p:getInventory():getItems();for i=0,items:size()-1 do local x=items:get(i);if x and x.getFullType and x:getFullType()==ft and not before[x:getID()] then target=x end end end
     if target then target:getModData().PRPGEForge=fl;X.Apply(target);X.Sync(p,target) end
    end
    return r
   end
  end
  wrap('EnhanceWeapon');wrap('SoulImbueWeapon')
 end
end
X.ONLY_FORGE=true
PRPGE_BankForge=X
return X
