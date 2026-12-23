-- P16.20: local watch assignment only. Existing Stay/Guard and combat retain ownership.
require 'TDDUPCompat/91_TheodoreIntegration'
local C=TDDUPCompat
if C.TheodoreSupervision then return end
require 'TDDUPCompat/96_ChildCareTargets'
local A,T=C.TheodoreCareAdapter,C.ChildCareTargets
local S={active=nil,nextPoll=0}
C.TheodoreSupervision=S
local function now() return getTimestampMs() end
local function busy(b)
    if C.active or (C.CareCycle and C.CareCycle.active) or (C.FamilyLeisure and C.FamilyLeisure.active) then return true end
    if C.call(b,'isAsleep') or C.call(b,'getVehicle') or C.call(b,'isPerformingAnAction') or C.call(b,'isPlayerMoving') or C.call(b,'isAiming') then return true end
    local core=TDDUPCompanionCore and TDDUPCompanionCore.state
    if core and core.householdTaskActive then return true end
    return false
end
local function speaker(b,s)
    if s.busy or s.danger or busy(b) then return false end
    local key,line=T.priority(s)
    return T.speak(b,s,key,line)
end
local function pair(p,b)
    return p and b and p==C.getControl() and C.getPartner(p)==b and C.isLiveSpouse(b) and not C.call(b,'isDead')
end
function S.stop(reason)
    if S.active then C.trace('P16.20 R4 child watch ended: '..tostring(reason));S.active=nil end
end
function S.check(p,b,selected)
    if not pair(p,b) then return false,'Bonded spouse unavailable' end
    if not A.near(p,b,4) then return false,'Move closer to your spouse' end
    local s
    if selected then s=T.read(p,selected.kind) else s=T.choose(p,b) end
    local why="No nearby child available"
    if selected and s and s.body~=selected.body then return false,"Child changed" end
    if not s then return false,why end
    if not A.near(b,s.body,4) then return false,'Spouse must be near the child in the same room' end
    local report=T.describe(s)
    C.msg(p,report);C.trace('P16.20 '..report)
    speaker(b,s)
    return true
end
function S.start(p,b,selected)
    if not pair(p,b) or not A.near(p,b,4) then return false,'Move closer to your bonded spouse' end
    if not C.stationaryMode(b) then return false,'Order spouse Stay Here first' end
    local s
    if selected then s=T.read(p,selected.kind) else s=T.choose(p,b) end
    local why="No nearby child available"
    if selected and s and s.body~=selected.body then return false,"Child changed" end
    if not s then return false,why end
    if not A.near(b,s.body,4) then return false,'Place spouse near the child in the same room' end
    if busy(b) or s.danger then return false,'Wait until spouse and child are safe and available' end
    S.active={p=p,b=b,kind=s.kind,body=s.body,mode=C.stationaryMode(b),nextSpeech=now()+30000,ambientAt=now()+60000,lastKey=nil}
    C.trace('P16.20 R4 child watch started: '..s.kind..'; stationary supervision')
    C.msg(p,'Spouse is watching the child');speaker(b,s)
    return true
end
function S.update()
    local a=S.active
    if not a then return end
    local t=now()
    if t<S.nextPoll then return end
    S.nextPoll=t+2000
    if not T.enabled() or A.directControl() or not pair(a.p,a.b) or C.stationaryMode(a.b)~=a.mode then S.stop('order or caregiver changed');return end
    local s,why=T.read(a.p,a.kind)
    if not s or s.body~=a.body then S.stop(why or 'Child changed or following');return end
    -- Theodore can move naturally. Pause without moving either actor; resume on return.
    if not A.near(a.b,s.body,4) then return end
    if t<a.nextSpeech or s.busy or s.danger or busy(a.b) then return end
    local key=T.priority(s)
    if key~='well' and (key~=a.lastKey or t>=(a.repeatAt or 0)) then
        if speaker(a.b,s) then a.lastKey=key;a.repeatAt=t+120000 end
        a.nextSpeech=t+30000
    elseif key=='well' then
        a.lastKey=nil
        if C.Config.TheodoreAmbientCare and t>=(a.ambientAt or 0) then
            local line,idx=T.ambientLine(s)
            if T.speak(a.b,s,'ambient',line,idx) then a.ambientAt=t+90000+(ZombRand and ZombRand(60000) or 0) else a.ambientAt=t+10000 end
        end
    end
end
if Events and Events.OnTick then Events.OnTick.Add(function()
    if not S.active then return end
    local ok,e=pcall(S.update)
    if not ok then S.stop('runtime exception');C.warn('P16.20 supervision: '..tostring(e)) end
end) end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function() S.active=nil;S.nextPoll=0 end) end
