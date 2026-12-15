-- P2 safe ambient care: fixed-cadence, Stay only, adjacent fixtures, original actions.
-- Disabled by default. Enable AutoCareStay in 00_Core.lua after manual tests.
require "TDDUPCompat/45_CareNavigation"
local C = TDDUPCompat
C.__P7LoadedModules = C.__P7LoadedModules or {}
if C.__P7LoadedModules["50_AutoCare"] then return end
C.__P7LoadedModules["50_AutoCare"] = true
local function needsCheck()
    if C.Config.CoordinatedStayCare then return end -- P9 coordinator owns priorities
    if not C.Config.AutoCareStay or not C.isSP() or C.active then return end
    local p=C.getControl()
    local b=p and C.getPartner(p) or nil
    if not b then return end
    local ok= C.readyCare(p,b,true)
    if not ok then return end
    local md=b:getModData()
    local now=getGameTime and getGameTime():getWorldAgeHours() or 0
    if now < (tonumber(md.TDDUPCompatCareCooldownUntil) or 0) then return end
    local actionStarted=false
    if C.hasMod("NC_NaturesCall") and NaturesCall and NaturesCall.State then
        local ok2,snap=pcall(NaturesCall.State.getDetailedSnapshot,b)
        if ok2 and type(snap)=="table" and not snap.reliefExempt then
            local bfill=tonumber(snap.bladderFill) or 0
            local ffill=tonumber(snap.bowelFill) or 0
            local limit=C.Config.AutoToiletFill or 70
            local kind=ffill>=limit and ffill>=bfill and "feces" or (bfill>=limit and "urine" or nil)
            if kind then actionStarted=select(1,C.nativeToilet(kind,p,b,true))==true end
        end
    end
    if not actionStarted and C.hasMod("LifestyleHobbies") then
        local hygiene=tonumber(md.hygieneNeed) or 0
        if hygiene >= (C.Config.AutoBrushHygiene or 70) then
            actionStarted=select(1,C.nativeBrushTeeth(p,b,true))==true
        end
    end
    if not actionStarted and C.Config.AutoTABASShower and C.Config.ExperimentalTABASShower
       and C.hasMod("TakeABathAndShowerNew") then
        local grime=tonumber(md.tabas_BodyGrime) or 0
        if grime >= (C.Config.AutoShowerGrime or 70) then
            actionStarted=select(1,C.nativeShower(p,b,true))==true
        end
    end
    if actionStarted then
        -- Even if the queue instantly fails, avoid re-queuing every in-game minute.
        md.TDDUPCompatCareCooldownUntil=now+0.5
    end
end
if Events.EveryOneMinute then Events.EveryOneMinute.Add(function()
    local ok,err=pcall(needsCheck)
    if not ok then C.warn("autocare: "..tostring(err)) end
end) end
