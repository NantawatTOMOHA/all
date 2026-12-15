-- P16: TDDUP-only safe replacement for its Red Days GetStatus bridge.
-- Never call RD_CycleManager.getPMSseverity(): upstream expects the active
-- player's global ICdata, and throws repeatedly for an inactive spouse.
require 'TDDUPCompat/00_Core'
local C=TDDUPCompat
C.__P7LoadedModules=C.__P7LoadedModules or {}
if C.__P7LoadedModules['25_RedDaysSafety'] then return end
C.__P7LoadedModules['25_RedDaysSafety']=true
local function number(v,f) return tonumber(v) or f end
local function lower(s) return string.lower(tostring(s or 'none')) end
local function patch()
    local WBR=WolfBondRelationship
    local bridge=WBR and WBR.RedDaysBridge
    if not bridge or bridge.__TDDUPCompatSafeP16 then return end
    bridge.__TDDUPCompatSafeP16=true
    bridge.GetStatus=function(character)
        local status={loaded=false,phase='none',pmsSeverity=0,leak=false,leakLevel=0.42,
                      multiplier=1.0,redPhase=false,ovulating=false,follicularPhase=false,
                      lutealPhase=false,source='none',note='Red Days not initialized for this character'}
        local okLoaded,loaded=pcall(bridge.IsLoaded)
        status.loaded=okLoaded and loaded==true
        if not status.loaded or not character then
            pcall(bridge.ExportToModData,character,status)
            return status
        end
        local cfg=WBR.Config and WBR.Config.RedDays or {}
        local allowAll=SandboxVars and SandboxVars.RedDays and SandboxVars.RedDays.affectsAllGenders
        if cfg.ApplyOnlyToFemalesUnlessRedDaysAffectsAllGenders and not allowAll then
            local okFemale,female=pcall(function() return character:isFemale() end)
            if okFemale and female==false then
                status.note='Red Days not applicable to character'
                pcall(bridge.ExportToModData,character,status)
                return status
            end
        end
        local ok,md=pcall(function() return character:getModData() end)
        local ic=ok and md and (md.ICdata or (type(md.RedDays)=='table' and md.RedDays.ICdata)) or nil
        if type(ic)~='table' then
            status.note='Red Days has no per-character ICdata; neutral result'
            pcall(bridge.ExportToModData,character,status)
            return status
        end
        local cycle=ic.currentCycle or ic.cycle or ic.CurrentCycle
        if type(cycle)~='table' then
            status.note='Red Days has no valid per-character cycle; neutral result'
            pcall(bridge.ExportToModData,character,status)
            return status
        end
        local phase=cycle.current_phase or cycle.phase or cycle.currentPhase or cycle.Phase
        local manager=RD_CycleManager or RDCycleManager
        if not phase and manager then
            local okPhase,value=pcall(function()
                if manager.getCurrentCyclePhase then return manager.getCurrentCyclePhase(cycle) end
                return nil
            end)
            if okPhase then phase=value end
        end
        status.phase=tostring(phase or 'unknown')
        status.source='characterModData.ICdata/safe'
        status.note='Red Days character cycle read without player-global PMS API'
        status.pmsSeverity=math.max(0,math.min(100,number(ic.PMSseverity or ic.pmsSeverity,0)))
        status.leakLevel=number(ic.LeakLevel or ic.leakLevel,0.42)
        status.leak=ic.LeakSwitchState==true or ic.leak==true or ic.leaking==true or status.leakLevel<0.42
        local phaseLower=lower(status.phase)
        status.redPhase=phaseLower:find('red',1,true)~=nil or phaseLower=='period' or phaseLower=='menstruation'
        status.ovulating=phaseLower:find('ovulat',1,true)~=nil
        status.follicularPhase=phaseLower:find('follicular',1,true)~=nil
        status.lutealPhase=phaseLower:find('luteal',1,true)~=nil
        if status.redPhase then status.multiplier=status.multiplier*number(cfg.RedPhaseMultiplier,0.65)
        elseif status.ovulating then status.multiplier=status.multiplier+number(cfg.OvulationBonus,0.05) end
        status.multiplier=status.multiplier-status.pmsSeverity/100*number(cfg.PMSMaxPenalty,0.15)
        if status.leak then status.multiplier=status.multiplier-number(cfg.LeakPenalty,0.2) end
        status.multiplier=math.max(0.45,math.min(1.10,status.multiplier))
        pcall(bridge.ExportToModData,character,status)
        return status
    end
    C.trace('RED DAYS GUARD ACTIVE: character cycle required; unsafe global PMS accessor bypassed')
end
-- Patch in load order and again at game start (other mods can initialize late).
if Events and Events.OnGameStart then Events.OnGameStart.Add(function()
    local ok,err=pcall(patch)
    if not ok then C.warn('Red Days guard setup skipped: '..tostring(err)) end
end) end
pcall(patch)
