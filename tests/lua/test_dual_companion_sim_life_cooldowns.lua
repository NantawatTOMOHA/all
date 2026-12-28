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
assert(SL.recordActivity(2,"brushing_teeth","completed","sink")==true,
    "brushing_teeth must be a valid Sim Life activity")
local after = SL.getProfile(2)
assert(after.needs.hygiene==math.min(100,before+12),
    "successful brushing must improve only the profile hygiene need")
assert(after.mood.current=="relaxed","brushing activity mood must be relaxed")
assert(after.activityCounts.brushing_teeth==1,"brushing activity count must increment once")
assert(SL.recordActivity(1,"brushing_teeth","completed","sink")==true,
    "profile activity recording retains existing slot semantics")
print("Dual Companion Sim Life cooldown tests passed")
