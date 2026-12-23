-- P16.20 R4: target-aware read-only childcare, optional Theodore provider gate.
require 'TDDUPCompat/91_TheodoreIntegration'
local C=TDDUPCompat
if C.ChildCareTargets then return end
local A=C.TheodoreCareAdapter
local T={nextSpeech=0,lastLine={}}
C.ChildCareTargets=T
function T.enabled()
    return C.TheodoreSpawnPolicy and C.TheodoreSpawnPolicy.providerEnabled() and not A.directControl()
end
function T.native()
    if not T.enabled() then return end
    local I=TDDUPChildIdentityNames
    if not I or not I.ResolveChild or not I.Record then return end
    local child=I.ResolveChild()
    if not child or C.call(child,'isDead') or not C.call(child,'getCurrentSquare') then return end
    local m=C.call(child,'getModData')
    if not m or m.isTheodore or not (m.WolfBondFamilyRole=='child' or m.familyRole=='child' or m.WolfBondChildActor==true or m.WolfBondChildID~=nil or m.WolfBondChildId~=nil or m.WolfBondP35JPartyStyleChild==true or m.TDDUPHF67GAutoChild==true) then return end
    local r=I.Record(child)
    local age=r and tonumber(r.ageYears or r.debugAgeYears)
    if not age or age<0 or age>=18 or type(r.needs)~='table' then return end
    return child,r,m
end
function T.nativeDanger()
    local h=WolfBond and WolfBond.FamilyStateHub
    local s=h and h.lastSnapshot
    -- Fail closed until the existing family threat snapshot is available.
    return not s or not s.situation or s.situation.breachDanger~=false
end
function T.read(p,kind)
    if not T.enabled() then return nil,'Childcare integration disabled' end
    if kind=='external' then
        local s,why=A.read(p);if s then s.kind=kind end;return s,why
    end
    if kind~='native' then return nil,'No child selected' end
    local child,r,m=T.native()
    if not child then return nil,'Native child not available' end
    local n=r.needs
    local hunger,thirst,fear,stress,fatigue=tonumber(n.hunger),tonumber(n.thirst),tonumber(n.fear),tonumber(n.stress),tonumber(n.fatigue)
    if not hunger or not thirst or not fear or not stress or not fatigue then return nil,'Child needs not initialized' end
    return {kind=kind,body=child,food=100-hunger,water=100-thirst,fear=fear,stress=stress,fatigue=fatigue,sickness=tonumber(n.sickness),happiness=tonumber(n.happiness),following=m.TDDUPHF67G3FollowMode~='stay',danger=T.nativeDanger(),busy=C.call(child,'isAsleep') or C.call(child,'getVehicle') or C.call(child,'isPerformingAnAction') or C.call(child,'isPlayerMoving')}
end
function T.choose(p,b)
    if not T.enabled() then return end
    local best,bestDist
    for _,kind in ipairs({'native','external'}) do
        local s=T.read(p,kind)
        if s and A.near(b,s.body,4) then
            local dx,dy=b:getX()-s.body:getX(),b:getY()-s.body:getY()
            local dist=dx*dx+dy*dy
            if not bestDist or dist<bestDist then best,bestDist=s,dist end
        end
    end
    return best
end
local function pick(pool) return pool[(ZombRand and ZombRand(#pool) or 0)+1] end
function T.address(s)
    if s.kind=='external' then return pick({'Theodore','sweetheart','kiddo'}) end
    local I=TDDUPChildIdentityNames
    local pets=I and I.GetPetNames and I.GetPetNames(s.body)
    if type(pets)=='table' and #pets>0 then return pick(pets) end
    return pick({'sweetheart','kiddo','love'})
end
function T.priority(s)
    if s.kind=='external' then
        local k,line=A.priority(s)
        return k,(line:gsub('^Theodore,',function() return T.address(s)..',' end))
    end
    local address=T.address(s)
    if s.danger then return 'danger','Stay close and stay safe.' end
    if s.water<25 then return 'water','You need something to drink, '..address..'.' end
    if s.food<25 then return 'food','We should get you something to eat, '..address..'.' end
    if s.fear>55 or s.stress>60 then return 'distress','I am right here with you, '..address..'.' end
    if s.sickness and s.sickness>50 or s.fatigue>75 then return 'rest','You should get some rest, '..address..'.' end
    return 'well','I am right here if you need anything, '..address..'.'
end
function T.describe(s)
    if s.kind=='external' then return A.describe(s) end
    return string.format('Child: food %d, water %d, fatigue %d, fear %d, stress %d',math.floor(s.food),math.floor(s.water),math.floor(s.fatigue),math.floor(s.fear),math.floor(s.stress))
end
local lines={
 'I love you, %s.', 'I am so glad you are here with us.', 'You mean the world to me, %s.',
 'We are in this together, %s.', 'You can always come to me if you need anything.',
 'I am proud of you, %s.', 'It is good to have a quiet moment together.',
 'You are not alone, %s.', 'I am happy just being here with you.', 'We will take it one day at a time, %s.',
 'You make the hard days a little brighter.', 'I am always in your corner, %s.'
}
function T.ambientLine(s)
    local prev=T.lastLine[s.kind]
    local i=(ZombRand and ZombRand(#lines) or 0)+1
    if i==prev then i=i%#lines+1 end
    return string.format(lines[i],T.address(s)),i
end
function T.dialogueBusy()
    local pd=WolfBond and WolfBond.PairedDialogue
    return pd and type(pd.isDialogueBusy)=='function' and pd.isDialogueBusy() or false
end
function T.speak(b,s,key,line,idx)
    local t=getTimestampMs()
    if t<T.nextSpeech or T.dialogueBusy() or not WolfCompanion or type(WolfCompanion.sayDialogue)~='function' then return false end
    local ok,v=pcall(WolfCompanion.sayDialogue,b,'childcare_'..s.kind..'_'..key,line,{cooldownKey='compat_childcare',cooldownTicks=300})
    if ok and v==true then
        T.nextSpeech=t+30000
        if idx then T.lastLine[s.kind]=idx end
        C.trace('P16.20 R4 childcare dialogue accepted: '..s.kind..' '..key)
        return true
    end
    return false
end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function() T.nextSpeech=0;T.lastLine={} end) end
