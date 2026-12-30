-- Sim Life profile-local cooldown and hygiene activity tests (Lua 5.1).
local tick = 1000
getTimestampMs = function() return tick end
Bridge = {mp=false,store={bodyId="primary-1",dualCompanionBodyId="secondary-1"}}
DualCompanion = {}
dofile("stay/DualCompanion/42/media/lua/client/DualCompanionSimLife.lua")
local SL = DualCompanion.SimLife

local ok, info = SL.ensure(2)
assert(ok and info.actorId=="secondary-1","secondary profile must initialize")
local initial = SL.getProfile(2)
assert(type(initial.cooldowns)=="table","new profile must include a cooldown map")
assert(initial.needs.hygiene==70,"new profile hygiene baseline must remain unchanged")

assert(SL.setCooldown(2,"brush_teeth",112)==true,"valid profile cooldown must persist")
local left = SL.cooldownLeft(2,"brush_teeth",100)
assert(left==12,"cooldown remaining must use world-age hours")
assert(SL.cooldownLeft(2,"brush_teeth",112)==0,"expired cooldown must clear")
local afterExpiry = SL.getProfile(2)
assert(afterExpiry.cooldowns.brush_teeth==nil,"expired cooldown must be removed from profile")

assert(SL.setCooldown(1,"brush_teeth",112)==false,"Companion 1 cooldown mutation must reject")
assert(SL.cooldownLeft(1,"brush_teeth",100)==nil,"Companion 1 cooldown read must reject")
assert(SL.setCooldown(2,"bad key",112)==false,"invalid cooldown key must reject")
assert(SL.setCooldown(2,"brush_teeth",-1)==false,"negative cooldown expiry must reject")
assert(SL.cooldownLeft(2,"brush_teeth",0/0)==nil,"non-finite world-age clock must reject")

for i=1,16 do
    assert(SL.setCooldown(2,"test_"..i,200+i)==true,"bounded cooldown slot should accept entry "..i)
end
assert(SL.setCooldown(2,"overflow",300)==false,"profile cooldown map must enforce its 16-key cap")

local before = SL.getProfile(2).needs.hygiene
assert(SL.recordActivity(2,"brushing_teeth","completed","sink","brush-task-1")==true,
    "brushing_teeth must be a valid Sim Life activity")
local after = SL.getProfile(2)
assert(after.needs.hygiene==math.min(100,before+12),
    "successful brushing must improve only the profile hygiene need")
assert(after.mood.current=="relaxed","brushing activity mood must be relaxed")
assert(after.activityCounts.brushing_teeth==1,"brushing activity count must increment once")
local duplicateOK, duplicateStatus=SL.recordActivity(2,"brushing_teeth","completed",
    "sink retry","brush-task-1")
assert(duplicateOK==true and duplicateStatus=="already-recorded",
    "a repeated activity operation ID must be an idempotent success")
local afterDuplicate=SL.getProfile(2)
assert(afterDuplicate.needs.hygiene==after.needs.hygiene
        and afterDuplicate.activityCounts.brushing_teeth==1,
    "duplicate activity receipt must not apply hygiene or activity count twice")
assert(SL.recordActivity(2,"brushing_teeth","completed","sink","invalid key")==false,
    "activity idempotency keys must reject unsafe characters")
local receiptCount=0
for _ in pairs(afterDuplicate.activityReceipts) do receiptCount=receiptCount+1 end
assert(receiptCount==1,"activity receipt must persist in Companion 2 profile")
for i=1,40 do
    assert(SL.recordActivity(2,"reading","interrupted","receipt cap","receipt-"..i)==true,
        "bounded activity receipt test should accept unique operations")
end
local boundedReceipts=SL.getProfile(2).activityReceipts
receiptCount=0
for _ in pairs(boundedReceipts) do receiptCount=receiptCount+1 end
assert(receiptCount==SL.MAX_ACTIVITY_RECEIPTS,
    "activity idempotency receipts must remain bounded across profile writes")
assert(SL.recordActivity(1,"brushing_teeth","completed","sink")==true,
    "profile activity recording retains existing slot semantics")
print("Dual Companion Sim Life cooldown tests passed")
