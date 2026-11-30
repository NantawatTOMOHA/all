-- B42.21: observe authoritative vanilla complete(), never client reward claims.
-- Injury and physical-item records survive respec; no timed XP quotas.
local M={patched={}}
M.REWARDS={ISApplyBandage={1,2},ISCleanBurn={1,2},ISRemoveGlass={3,5},
 ISRemoveBullet={5,8},ISStitch={3,5},ISSplint={5,8},
 ISFixVehiclePartAction={2},ISRepairEngine={5},ISFixGenerator={3},ISUninstallVehiclePart={1}}
local medical={ISApplyBandage=true,ISCleanBurn=true,ISRemoveGlass=true,ISRemoveBullet=true,ISStitch=true,ISSplint=true}
local function authority() return not (isClient and isClient()) end
local function call(o,k)
 if not o or not o[k] then return nil end
 local ok,v=pcall(function() return o[k](o) end)
 if ok then return v end
end
local function num(o,k) local v=call(o,k);return type(v)=='number' and v==v and v or 0 end
local function state(o)
 local md=call(o,'getModData');if not md then return nil end
 if type(md.PRPGEActivity35)~='table' then md.PRPGEActivity35={} end
 return md.PRPGEActivity35
end
local function live(p) return p and call(p,'isDead')~=true end
local function healthy(b)
 return call(b,'HasInjury')==false and call(b,'bandaged')==false and call(b,'stitched')==false
  and num(b,'getSplintFactor')==0 and num(b,'getHealth')>=100
end
-- Called sparsely, only for players with injury ledgers. Repeated treatments
-- stay consumed until the body part is actually observed fully recovered.
function M.ObservePatient(p)
 if not authority() then return end
 local md=call(p,'getModData');local s=md and md.PRPGEActivity35
 if not s or not s.injuries or not next(s.injuries) then return end
 local parts=call(call(p,'getBodyDamage'),'getBodyParts');if not parts then return end
 for index in pairs(s.injuries) do
  local i=tonumber(index)
  if i and i>=0 and i<parts:size() and healthy(parts:get(i)) then s.injuries[index]=nil end
 end
end
local function patient(a) return call(a.bodyPart,'getParentChar') or a.otherPlayer end
local function object(a,name)
 if medical[name] then return a.bodyPart end
 if name=='ISFixGenerator' then return a.generator end
 return a.part or a.vehiclePart
end
local function capture(a,name)
 local b=object(a,name);if not b then return nil end
 local s={obj=b,condition=num(b,'getCondition')}
 if medical[name] then
  local p=patient(a);if not live(p) then return nil end
  M.ObservePatient(p)
  s.patient=p;s.index=num(b,'getIndex');s.injured=call(b,'HasInjury')==true
  s.bandaged=call(b,'bandaged')==true;s.life=num(b,'getBandageLife')
  s.bandageXP=call(b,'isGetBandageXp')==true
  s.wash=call(b,'isNeedBurnWash')==true;s.burn=num(b,'getBurnTime')
  s.glass=call(b,'haveGlass')==true;s.bullet=call(b,'haveBullet')==true
  s.stitched=call(b,'stitched')==true;s.deep=call(b,'isDeepWounded')==true
  s.splint=num(b,'getSplintFactor');s.fracture=num(b,'getFractureTime')
 elseif name=='ISUninstallVehiclePart' then s.item=call(b,'getInventoryItem') end
 return s
end
local function successful(a,name,s)
 local b=s.obj
 if name=='ISApplyBandage' then
  return a.doIt==true and s.injured and s.bandageXP and not s.bandaged and call(b,'bandaged')==true and num(b,'getBandageLife')>0
 elseif name=='ISCleanBurn' then return s.burn>0 and s.wash and call(b,'isNeedBurnWash')==false
 elseif name=='ISRemoveGlass' then return s.glass and call(b,'haveGlass')==false
 elseif name=='ISRemoveBullet' then return s.bullet and call(b,'haveBullet')==false
 elseif name=='ISStitch' then return a.doIt==true and s.deep and not s.stitched and call(b,'stitched')==true
 elseif name=='ISSplint' then return a.doIt==true and s.fracture>0 and s.splint==0 and num(b,'getSplintFactor')>0
 elseif name=='ISUninstallVehiclePart' then return s.item~=nil and call(b,'getInventoryItem')==nil
 end
 local delta=math.min(100,num(b,'getCondition'))-s.condition
 -- Generator vanilla repairs start at four condition; engines may gain one.
 return delta>=((name=='ISRepairEngine' and 1) or (name=='ISFixGenerator' and 4) or 5)
end
local settingNames={ISApplyBandage='Bandage',ISCleanBurn='Burn',ISRemoveGlass='Glass',ISRemoveBullet='Bullet',ISStitch='Stitch',ISSplint='Splint',ISFixVehiclePartAction='PartRepair',ISRepairEngine='EngineRepair',ISFixGenerator='GeneratorRepair',ISUninstallVehiclePart='Uninstall'}
local categories={care=true,maintenance=true,Craft=true,Farming=true,Survival=true,Cooking=true}
function M.Credit(p,key,group,other)
 if not authority() or not live(p) or not categories[group] then return false end
 local cfg=require 'PRPGE_Settings'
 if not cfg.Get('ActionXPEnabled') then return false end
 local amount=cfg.Get(key);if type(amount)~='number' or amount<=0 then return false end
 require('RPG_Server_Commands').GiveXP(p,amount)
 return true
end
local function finish(a,name,s)
 if not s or not live(a.character) or not successful(a,name,s) then return end
 local p=a.character;local actor=state(p);if not actor then return end
 local record,key
 if medical[name] then
  local ps=state(s.patient);if not ps then return end
  ps.injuries=ps.injuries or {};key=tostring(s.index)
  record=ps.injuries[key] or {};ps.injuries[key]=record
  if record[name] then return end
  -- A completed necessary treatment belongs to this injury, not the clock.
  record[name]=true
 else
  record=state(name=='ISUninstallVehiclePart' and s.item or s.obj)
  if not record then return end
  key=name
  -- Salvage is paid once per physical item, shared between mechanics.
  if name=='ISUninstallVehiclePart' then
   if record.salvaged then return end;record.salvaged=true
   -- Vanilla has already sent the removed item: synchronize its new marker
   -- too, so moving/reinstalling that item preserves the consumed reward.
   if isServer and isServer() and syncItemModData then syncItemModData(p,s.item) end

  end
 end
 local other=medical[name] and s.patient~=p and s.patient or nil
 local keyName=settingNames[name]..(other and 'OtherXP' or 'XP')
 M.Credit(p,keyName,medical[name] and 'care' or 'maintenance',other)
end
function M.InstallClass(name,cls)
 if not authority() or M.patched[name] or not M.REWARDS[name] or type(cls)~='table' then return end
 local original=rawget(cls,'complete');if type(original)~='function' then return end
 cls.complete=function(self,...)
  if not authority() or self._PRPGE_ACTIVITY35 then return original(self,...) end
  self._PRPGE_ACTIVITY35=true
  local before=capture(self,name)
  local a,b,c=original(self,...)
  if a~=false then finish(self,name,before) end
  return a,b,c
 end
 M.patched[name]=true
end
function M.Install() for name in pairs(M.REWARDS) do M.InstallClass(name,_G[name]) end end
-- ActionSupport owns loading and late-class retries. There is no client command.
if Events and Events.OnTick then
 local ticks=0
 require('PRPGE_Tick').Add(function()
  if not authority() then return end
  ticks=ticks+1;if ticks%600~=0 then return end
  if isServer and isServer() and getOnlinePlayers then
   local players=getOnlinePlayers();for i=0,players:size()-1 do M.ObservePatient(players:get(i)) end
  elseif getNumActivePlayers and getSpecificPlayer then
   for i=0,getNumActivePlayers()-1 do M.ObservePatient(getSpecificPlayer(i)) end
  end
 end)
end
return M
