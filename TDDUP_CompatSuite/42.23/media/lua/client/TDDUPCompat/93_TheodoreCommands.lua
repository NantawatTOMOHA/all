-- P16.21 R5: stable childcare menu; action readiness evaluated at click time.
require 'TDDUPCompat/92_TheodoreSupervision'
local C=TDDUPCompat
if C.TheodoreCommands then return end
local A,S,T=C.TheodoreCareAdapter,C.TheodoreSupervision,C.ChildCareTargets
require 'TDDUPCompat/97_ChildNutrition'
local N=C.ChildNutrition
require 'TDDUPCompat/99_ChildCareTasks'
local Q=C.ChildCareTasks
local U={}
C.TheodoreCommands=U
local function key(actor)
    if not actor or not WolfBond or type(WolfBond.getCharacterKey)~='function' then return nil end
    local ok,v=pcall(WolfBond.getCharacterKey,actor)
    if ok and v and tostring(v)~='' then return tostring(v) end
end
local function same(a,b)
    if not a or not b then return false end
    if a==b then return true end
    local ka,kb=key(a),key(b);return ka~=nil and ka==kb
end
local function menuPair(member)
    if not T.enabled() or A.directControl() then return end
    local p=C.getControl();local b=p and C.getPartner(p)
    if not p or not b or (member and not same(member,b)) then return end
    return p,b
end
local function refusal(p,kind,why)
    why=tostring(why or 'Childcare unavailable')
    C.trace('P16.21 R5 childcare refused: '..tostring(kind)..' reason='..why)
    C.msg(p,why)
    return false
end
local function invoke(data,kind)
    local p=C.getControl()
    if not T.enabled() or A.directControl() then return refusal(p,kind,'Switch back or enable childhood integration first') end
    if not p or not data or not same(p,data.player) then return refusal(p,kind,'Controlled parent changed; reopen the command wheel') end
    local b=C.getPartner(p)
    if not b or not same(b,data.member) then return refusal(p,kind,'Bonded spouse changed or unavailable; reopen the command wheel') end
    if kind=='watch' and Q.active and Q.active.kind=='watch' then Q.cancel('manual stop');return true end
    if kind=='watch' and S.active and same(S.active.b,b) then S.stop('manual stop');C.msg(p,'Child watch stopped');return true end
    if not C.isLiveSpouse(b) then return refusal(p,kind,'Spouse is not available for autonomous care') end
    if not A.near(p,b,4) then return refusal(p,kind,'Move within four tiles of your spouse, in the same room') end
    -- Resolve live child at execution. A selection captured while opening the wheel
    -- must still be the same child; do not silently switch to a sibling.
    local s,why
    if data.selected then
        s,why=T.read(p,data.selected.kind)
        if not s then return refusal(p,kind,why or 'Selected child is unavailable') end
        if s.body~=data.selected.body then return refusal(p,kind,'Selected child changed; reopen the command wheel') end
        if not A.near(b,s.body,8) then return refusal(p,kind,'Child must be within eight tiles in the same room') end
    else
        s=Q.choose(p,b)
        if not s then return refusal(p,kind,'No nearby child; bring the spouse and child together in the same room') end
    end
    C.trace('P16.21 R5 childcare selected: '..kind..' target='..s.kind..' caregiver='..tostring(key(b)))
    if kind=='food' or kind=='water' then
        local ok,reason=Q.request(p,b,s,kind,false)
        if not ok then return refusal(p,kind,reason) end
        C.msg(p,kind=='food' and 'Feeding request queued' or 'Water request queued')
        return true
    end
    local fn=kind=='watch' and function(p,b,s) return Q.request(p,b,s,'watch',false) end or S.check
    local ok,reason=fn(p,b,s)
    if not ok then return refusal(p,kind,reason) end
    return true
end
local function run(data,kind)
    local ok,result=pcall(invoke,data,kind)
    if not ok then
        C.warn('P16.21 R5 childcare command error: '..tostring(result))
        return refusal(C.getControl(),kind,'Childcare error; see console')
    end
    return result
end
U.run=run
local function label(b) return ((S.active and same(S.active.b,b)) or (Q.active and Q.active.kind=='watch' and same(Q.active.b,b))) and 'Stop Child Watch' or 'Watch Child' end
local function icon(name)
    if type(getTexture)~='function' then return nil end
    local ok,tex=pcall(getTexture,'media/ui/TDDUPCompatWheel/TDDUPCompat_UI_'..name..'.png')
    if ok then return tex end
end
local function configuredNutrition()
    local s=SandboxVars and SandboxVars.TDDUPCompat;local v=s and s.ChildNutrition
    return not (v==false or v==0 or v=='false' or v=='0')
end
local function selection(p,b)
    -- Selection is optional; absence or range never hides the command group.
    local ok,s=pcall(Q.choose,p,b)
    if ok then return s end
end
local function addRadial(menu,data)
    local p,b=menuPair(data and data.member)
    if not menu or not p then return end
    local d={player=p,member=b,selected=selection(p,b)}
    menu:addSlice('Check\nChild',icon('CheckChild'),run,d,'check')
    menu:addSlice(label(b)=='Stop Child Watch' and 'Stop Child\nWatch' or 'Watch\nChild',icon('WatchChild'),run,d,'watch')
    if configuredNutrition() then
        menu:addSlice('Feed\nChild',icon('FeedChild'),run,d,'food')
        menu:addSlice('Give Child\nWater',icon('WaterChild'),run,d,'water')
    end
end
local function addContext(menu,b)
    local p,partner=menuPair(b)
    if not menu or not p then return end
    local d={player=p,member=partner,selected=selection(p,partner)}
    menu:addOption('Check Child',d,run,'check')
    menu:addOption(label(partner),d,run,'watch')
    if configuredNutrition() then
        menu:addOption('Feed Child',d,run,'food')
        menu:addOption('Give Child Water',d,run,'water')
    end
end
local function install()
    if not T.enabled() then return end
    local w=WolfCompanion and WolfCompanion.CommandWheel
    if not w or type(w.addFlatRadialSlices)~='function' or type(w.addFlatContextOptions)~='function' then return end
    if not U.radial then
        local original=w.addFlatRadialSlices
        U.radial=function(menu,data,includeClose)
            data=data or {}
            local result=original(menu,data,includeClose)
            if result==true then
                local ok,e=pcall(addRadial,menu,data)
                if not ok then C.warn('P16.21 R5 childcare radial extension: '..tostring(e)) end
            end
            return result
        end
        w.addFlatRadialSlices=U.radial
    end
    if not U.context then
        local original=w.addFlatContextOptions
        U.context=function(menu,b,index)
            local result=original(menu,b,index)
            if result==true then
                local ok,e=pcall(addContext,menu,b)
                if not ok then C.warn('P16.21 R5 childcare context extension: '..tostring(e)) end
            end
            return result
        end
        w.addFlatContextOptions=U.context
    end
    if not U.reported then U.reported=true;C.trace('P16.21 R5 stable childcare commands installed (radial/context)') end
end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function()
    if not T.enabled() then return end
    local ok,e=pcall(install);if not ok then C.warn('P16.21 R5 menu install: '..tostring(e)) end
end) end
local ticks=0
if Events and Events.OnTick then Events.OnTick.Add(function()
    ticks=ticks+1;if ticks%120~=0 or not T.enabled() then return end
    local ok,e=pcall(install);if not ok and not U.failed then U.failed=true;C.warn('P16.21 R5 menu install: '..tostring(e)) end
end) end
