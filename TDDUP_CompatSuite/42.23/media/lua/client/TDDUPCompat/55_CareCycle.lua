-- P9 live-spouse care cycle: Stay rest -> native care -> nearest rest.
-- No snapshot-mode animation/pathfinding. No custom need or hygiene values.
require "TDDUPCompat/50_AutoCare"
local C=TDDUPCompat
C.__P7LoadedModules=C.__P7LoadedModules or {}
if C.__P7LoadedModules["55_CareCycle"] then return end
C.__P7LoadedModules["55_CareCycle"]=true
C.CareCycle=C.CareCycle or {}
local K=C.CareCycle
K.active=nil
K.nextAutoAt=0
K.tick=0
local function timeMs()
    local ok,n=pcall(function() return getTimestampMs and getTimestampMs() end)
    if ok and tonumber(n) then return tonumber(n) end
    return K.tick*33
end
local function stationary(b) return C.stationaryMode and C.stationaryMode(b) end
local function live(b) return C.isLiveSpouse and C.isLiveSpouse(b) end
local function activeTask(b)
    if C.CareSupplies and C.CareSupplies.active and C.CareSupplies.active.b==b then return 'care_supply_route' end
    local n=C.CareNavigation and C.CareNavigation.active
    if n and n.b==b then return "toilet_navigation" end
    if C.active and C.active.kind=="native" and C.active.b==b then return "native_action" end
    local H=TDDUPHousehold
    if H and H.state and H.state.active and H.state.npc==b then return "household_wash_or_other" end
    local S=TDDUPCompanionCore and TDDUPCompanionCore.SurvivalSelfCare
    if S and S.state and S.state.active and S.state.actor==b then return "inventory_eat_or_drink" end
    return nil
end
function K.begin(b,reason)
    if not b or not stationary(b) or not live(b) then return false end
    if K.active and K.active.b==b then return true end
    if K.active then return false end
    K.active={b=b,reason=tostring(reason or "care"),started=timeMs(),busySeen=false,lastBusyAt=0}
    if C.AmbientRest and C.AmbientRest.pauseForCare then
        C.AmbientRest.pauseForCare(K.active.reason,b)
    end
    C.trace("CARE PRIORITY: "..K.active.reason.."; rest paused; order="..tostring(stationary(b)))
    return true
end
local function endCare(reason,aborted)
    local a=K.active
    if not a then return end
    K.active=nil
    K.nextAutoAt=timeMs()+(aborted and math.max(30000,tonumber(C.Config.CareRetryMs) or 90000) or 15000)
    C.trace("CARE "..(aborted and "ABORT" or "COMPLETE")..": "..tostring(a.reason)
        .." result="..tostring(reason).."; nearest rest search queued")
    if C.AmbientRest then
        if C.AmbientRest.resumeAfterCare then
            C.AmbientRest.resumeAfterCare(a.b)
        else C.AmbientRest._careHold=false end
    end
end
function K.abort(reason) endCare(reason or "not_started",true) end
function K.finish(reason) endCare(reason or "done",false) end
local function nativeNeed(b)
    local core=TDDUPCompanionCore
    local S=core and core.SurvivalSelfCare
    if not S or not S.getNeeds or not S.tryStart then return nil end
    local ok,needs=pcall(S.getNeeds,b)
    if not ok or not needs then return nil end
    local thirst=tonumber(needs.thirst) or 0
    local hunger=tonumber(needs.hunger) or 0
    if C.Config.AutoInventoryNeeds and (thirst >= (tonumber(S.thirstStart) or 0.35)
       or hunger >= (tonumber(S.hungerStart) or 0.40)) then return "food_water",S end
    return nil
end
local function needToilet(b)
    if not C.hasMod("NC_NaturesCall") or not NaturesCall or not NaturesCall.State then return nil end
    local read=NaturesCall.State.getDetailedSnapshot
    if type(read)~="function" then return nil end
    local ok,snap=pcall(read,b)
    if not ok or type(snap)~="table" or snap.reliefExempt then return nil end
    local fillB=tonumber(snap.bladderFill) or 0
    local fillF=tonumber(snap.bowelFill) or 0
    local limit=tonumber(C.Config.AutoToiletFill) or 70
    if fillB<limit and fillF<limit then return nil end
    return (fillF>=limit and fillF>=fillB) and "feces" or "urine"
end
local function nextCare(p,b)
    -- Native personal care requires a live, visible, non-snapshot spouse.
    if not stationary(b) or not live(b) then return end
    if C.active or (C.CareNavigation and C.CareNavigation.active) or (C.CareSupplies and C.CareSupplies.active) then return end
    local state=TDDUPCompanionCore and TDDUPCompanionCore.state
    if state and (state.survivalSelfCareActive or state.partnerCareTaskActive) then return end
    if state and state.householdTaskActive and (not C.AmbientRest or not C.AmbientRest.active
        or state.householdTaskName~="compat-coolsit-stay") then return end
    local H=TDDUPHousehold
    if H and H.state and H.state.active then return end
    local R=C.AmbientRest
    if R and R.active and R.active.stage~="pose" then return end -- never interrupt walking midway
    local kind=needToilet(b)
    if kind and C.nativeToilet then
        if K.begin(b,"Nature's Call "..kind) then
            local ok,started,why=pcall(C.nativeToilet,kind,p,b,true)
            if not ok or started~=true then K.abort("toilet refused: "..tostring(why or started)) end
        end
        return
    end
    local need,S=nativeNeed(b)
    if need then
        if K.begin(b,"inventory hunger/thirst") then
            local ok,started,why=pcall(S.tryStart)
            if not ok or started~=true then K.abort("native inventory care refused: "..tostring(why or started)) end
        end
        return
    end
    if C.Config.AutoTABASShower and C.hasMod('TakeABathAndShowerNew') and C.simBath then
        local md=b:getModData()
        if (tonumber(md.tabas_BodyGrime) or 0)>=(tonumber(C.Config.AutoShowerGrime) or 70)
           and K.begin(b,'TABAS light shower/bath') then
            local ok,started,why=pcall(C.simBath,p,b,'shower',true)
            if not ok or started~=true then
                local okBath,bathStarted,bathWhy=pcall(C.simBath,p,b,'bath',true)
                if not okBath or bathStarted~=true then
                    K.abort('TABAS fixture not available: '..tostring(bathWhy or why))
                end
            end
            return
        end
    end
    if C.Config.AutoWashNeed and H and H.bodyNeedsWash and H.issue then
        local ok,dirty=pcall(H.bodyNeedsWash,b)
        if ok and dirty==true and K.begin(b,"household wash") then
            local done,started,why=pcall(H.issue,b,"wash",0)
            if not done or started~=true then
                K.abort("wash refused: "..tostring(why or started))
            elseif H.state and H.state.active~=true then
                local outcome=tostring(H.state.lastReason or "finished")
                if outcome=="wash_complete" or outcome=="nothing_dirty_to_wash" then K.finish(outcome)
                else K.abort("wash could not start: "..outcome) end
            end
            return
        end
    end
    if C.Config.AutoBrushCare and C.nativeBrushTeeth then
        local md=b:getModData()
        if md and (tonumber(md.hygieneNeed) or 0)>=(tonumber(C.Config.AutoBrushHygiene) or 70)
           and K.begin(b,"Lifestyle toothbrushing") then
            local ok,started,why=pcall(C.nativeBrushTeeth,p,b,true)
            if not ok or started~=true then K.abort("toothbrushing refused: "..tostring(why or started)) end
        end
    end
end
function K.requestHouseholdWash(p,b)
    local H=TDDUPHousehold
    if not H or not H.issue then return false,"TDDUP Household wash unavailable" end
    if not stationary(b) then return false,"Use Stay Here before requesting self-care wash" end
    if not live(b) then return false,"Spouse is in snapshot/offscreen mode" end
    if not K.begin(b,"manual household wash") then return false,"Self-care is busy" end
    local ok,started,why=pcall(H.issue,b,"wash",0)
    if not ok or started~=true then K.abort("household wash refused: "..tostring(why or started)); return false,tostring(why or started) end
    if H.state and H.state.active~=true then
        local outcome=tostring(H.state.lastReason or "finished")
        if outcome=="wash_complete" or outcome=="nothing_dirty_to_wash" then K.finish(outcome)
        else K.abort("wash could not start: "..outcome);return false,outcome end
    end
    return true
end
local function update()
    K.tick=K.tick+1
    if K.tick%45~=0 then return end
    if not C.isSP() or not C.Config.CoordinatedStayCare then return end
    local p=C.getControl()
    local b=p and C.getPartner(p) or nil
    local a=K.active
    if a then
        if b~=a.b or not stationary(a.b) or not live(a.b) then
            -- Do not re-seat if Follow, combat or snapshot has taken over.
            K.abort("spouse/order/snapshot changed")
            return
        end
        local busy=activeTask(a.b)
        if busy then
            a.busySeen=true
            a.lastBusyAt=timeMs()
            if not a.lastReported or a.lastReported~=busy then
                a.lastReported=busy;C.trace("CARE RUNNING: "..busy)
            end
            return
        end
        local t=timeMs()
        if a.busySeen then
            if t-(a.lastBusyAt or t)>1500 then K.finish("native task lane released") end
        elseif t-a.started>15000 then
            K.abort("no source task started")
        end
        return
    end
    if not C.Config.AutoCareStay or not b or timeMs()<K.nextAutoAt then return end
    nextCare(p,b)
end
if Events and Events.OnTick then Events.OnTick.Add(function()
    local ok,err=pcall(update)
    if not ok then C.warn("P9 CareCycle exception: "..tostring(err)) end
end) end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function()
    K.active=nil;K.nextAutoAt=0;K.tick=0
    C.trace("P9 CareCycle active; auto="..tostring(C.Config.AutoCareStay)
        .." inventory="..tostring(C.Config.AutoInventoryNeeds)
        .." wash="..tostring(C.Config.AutoWashNeed)
        .." TABAS light="..tostring(C.Config.SimulatedTABASHygiene).." snapshotActions=false")
end) end
