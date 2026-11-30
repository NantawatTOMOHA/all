-- v0.10.85: Tactician device battery life. The Tactician's nodes (batterySave) make the batteries of
-- the devices he carries last longer: flashlights, the pen light, the crafted electric lantern, radios,
-- walkie-talkies and the CD player (and the Survivor PDA, in PRPGE_PDABattery / PRPGE_PDABatteryServer).
-- How: once per in-game minute each carried device gets the game's own drain (its script UseDelta, the
-- values below) x (1 - saving). Set from the base, never multiplied again, so it never stacks; a device
-- picked up by someone else gets their own value. Runs on the owner's side and on the server (the same
-- value both sides), so it works wherever the engine drains the battery.
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
local Balance=require 'PRPGE_Balance'
local D={}
-- Script UseDelta of every vanilla battery device (Build 42.21 scripts).
D.LIGHTS={['Base.FlashLight_AngleHead']=.006,['Base.FlashLight_AngleHead_Army']=.0057,['Base.Flashlight_Crafted']=.008,
 ['Base.GunLight']=.001,['Base.HandTorch']=.006,['Base.Lantern_CraftedElectric']=.007,['Base.PenLight']=.001,['Base.Torch']=.007}
D.RADIOS={['Base.CDplayer']=.009,['Base.ManPackRadio']=.014,['Base.RadioBlack']=.007,['Base.RadioMakeShift']=.007,['Base.RadioRed']=.009,
 ['Base.WalkieTalkie1']=.007,['Base.WalkieTalkie2']=.008,['Base.WalkieTalkie3']=.009,['Base.WalkieTalkie4']=.01,['Base.WalkieTalkie5']=.014,
 ['Base.WalkieTalkieMakeShift']=.007}
-- The saving of a survivor (0 .. Balance cap): Tactician class path + his ring nodes.
function D.Save(nodes)
 if type(nodes)~='table' then return 0 end
 return Balance.Field(require('PRPGE_ReworkRuntime').Totals(nodes).batterySave or 0,nodes,'batterySave')   -- v0.10.89
end
function D.Factor(nodes) return 1-D.Save(nodes) end
local broken=false
local function apply(p)
 if broken or not p then return end
 local nodes=require('PRPGE_VanguardCore').GetNodes(p);local f=D.Factor(nodes)
 local ok,err=pcall(function()
  local items=p:getInventory():getItems()
  for i=0,items:size()-1 do
   local it=items:get(i);local ft=it:getFullType()
   local base=D.LIGHTS[ft]
   if base then
    local want=base*f;if math.abs(it:getUseDelta()-want)>1e-7 then it:setUseDelta(want) end
   else
    base=D.RADIOS[ft]
    if base then
     local dd=it:getDeviceData()
     if dd then local want=base*f;if math.abs(dd:getUseDelta()-want)>1e-7 then dd:setUseDelta(want) end end
    end
   end
  end
 end)
 if not ok then broken=true;print('[PRPGE Tactician] device battery life off: '..tostring(err)) end
end
D.Apply=apply
-- v0.10.89: generators. Each in-game minute, a running generator within D.GEN_RADIUS tiles of a survivor with
-- genFuelSave gets back that share of the fuel it burnt since the last check (only a drop counts: refuelling
-- never pays; never above the tank). The game's side that owns the world does it (server / single player).
D.GEN_RADIUS=12;D.genLast={};D.genStamp={}
function D.GenSave(nodes) if type(nodes)~='table' then return 0 end;return Balance.Field(require('PRPGE_ReworkRuntime').Totals(nodes).genFuelSave or 0,nodes,'genFuelSave') end
local genBroken=false
function D.Generators(p,stamp)
 if genBroken or not p or not getCell then return 0 end
 local save=D.GenSave(require('PRPGE_VanguardCore').GetNodes(p));if save<=0 then return 0 end
 local n=0
 local ok,err=pcall(function()
  local cell=getCell();local px,py,pz=math.floor(p:getX()),math.floor(p:getY()),math.floor(p:getZ() or 0)
  for x=px-D.GEN_RADIUS,px+D.GEN_RADIUS do for y=py-D.GEN_RADIUS,py+D.GEN_RADIUS do
   local sq=cell:getGridSquare(x,y,pz);local g=sq and sq:getGenerator()
   if g then
    local key=x..','..y..','..pz
    if D.genStamp[key]~=stamp then
     D.genStamp[key]=stamp
     local fuel=g:getFuel();local last=D.genLast[key]
     if g:isActivated() and last and fuel<last then
      local back=math.min((last-fuel)*save,math.max(0,g:getMaxFuel()-fuel))
      if back>0 then g:setFuel(fuel+back);fuel=fuel+back;n=n+1;if g.sync then pcall(function() g:sync() end) end end
     end
     D.genLast[key]=fuel
    end
   end
  end end
 end)
 if not ok then genBroken=true;print('[PRPGE Tactician] generator fuel saving off: '..tostring(err)) end
 return n
end
local function everyone()
 local mp=(isClient and isClient()) or (isServer and isServer())
 D.minute=(D.minute or 0)+1
 if isServer and isServer() and getOnlinePlayers then
  local list=getOnlinePlayers();for i=0,list:size()-1 do apply(list:get(i));D.Generators(list:get(i),D.minute) end
 elseif getSpecificPlayer then
  for n=0,3 do local p=getSpecificPlayer(n);if p then apply(p);if not mp then D.Generators(p,D.minute) end end end
 end
 return mp
end
D.Everyone=everyone
if Events and Events.EveryOneMinute then Events.EveryOneMinute.Add(everyone) end
PRPGE_TacticianDevices=D
return D
