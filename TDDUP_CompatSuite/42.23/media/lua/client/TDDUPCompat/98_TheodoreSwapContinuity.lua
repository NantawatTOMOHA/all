-- P16.21 R2: share Theodore's existing record across verified adult control handoffs.
-- Theodore's local data() reads getPlayer():getModData(), so wrapping only its public API is insufficient.
require 'TDDUPCompat/91_TheodoreIntegration'
local C=TDDUPCompat
if C.TheodoreSwapContinuity then return end
local H={}
C.TheodoreSwapContinuity=H
local function enabled()
    local A=C.TheodoreCareAdapter
    return A and A.enabled() and Theodore and type(Theodore.data)=='function'
end
local function md(actor) return C.call(actor,'getModData') end
local function install()
    if not C.isSP() or not C.hasMod('Theodore') then return end
    local D=WolfBond and WolfBond.DirectControl
    if not D or type(D.canSwitch)~='function' or type(D.switchToSpouse)~='function' or type(D.switchBack)~='function' then return end
    if D.switchToSpouse==H.to and D.switchBack==H.back then return true end
    local to,back=D.switchToSpouse,D.switchBack
    H.to=function(...)
        if not enabled() then return to(...) end
        local checked,ready,why,original,target=pcall(D.canSwitch)
        if not checked or ready~=true or not original or not target or original==target or getPlayer()~=original then return to(...) end
        local a,b=md(original),md(target)
        if not a or not b then return to(...) end
        local previousA,previousB=a.Theodore,b.Theodore
        local record=type(previousA)=='table' and previousA or {}
        -- Bind before ownership changes, including any callbacks inside the handoff.
        a.Theodore=record
        b.Theodore=record
        local ok,result,reason=pcall(to,...)
        if not ok or result~=true then
            if getPlayer()==original then
                if b.Theodore==record then b.Theodore=previousB end
                if a.Theodore==record then a.Theodore=previousA end
            end
            if not ok then error(result) end
            return result,reason
        end
        -- Only the original caregiver's established record wins over stale duplicates.
        H.original,H.target,H.record=original,target,record
        C.trace('P16.21 R2 Theodore shared record bound before spouse swap; intro='..tostring(record.chat and record.chat.firstMeeting))
        if previousB and previousB~=record then C.trace('P16.21 R2 Theodore stale secondary record replaced; original retained') end
        return result,reason
    end
    H.back=function(...)
        if not H.record then return back(...) end
        local original,target=H.original,H.target
        local a,b=md(original),md(target)
        -- Preserve the active record if Theodore's own debug reset replaced it.
        if a and b and getPlayer()==target and type(b.Theodore)=='table' then
            a.Theodore=b.Theodore
            H.record=b.Theodore
        end
        local result,reason=back(...)
        if result==true and getPlayer()==original then
            -- Retire the temporary alias; the original adult remains the canonical save owner.
            if b and b.Theodore==H.record then b.Theodore=nil end
            H.original,H.target,H.record=nil,nil,nil
            C.trace('P16.21 R2 Theodore shared record retained on return to original parent')
        end
        return result,reason
    end
    D.switchToSpouse=H.to
    D.switchBack=H.back
    C.trace('P16.21 R2 Theodore control handoff hooks installed')
    return true
end
local function start()
    H.original,H.target,H.record=nil,nil,nil
    local ok,e=pcall(install)
    if not ok then C.warn('P16.21 R2 Theodore handoff installation failed: '..tostring(e)) end
end
if Events and Events.OnGameStart then Events.OnGameStart.Add(start) end
if Events and Events.OnTick then
    local function retry()
        if not C.isSP() or not C.hasMod('Theodore') then Events.OnTick.Remove(retry);return end
        local ok,done=pcall(install)
        if ok and done then Events.OnTick.Remove(retry) end
    end
    Events.OnTick.Add(retry)
end
