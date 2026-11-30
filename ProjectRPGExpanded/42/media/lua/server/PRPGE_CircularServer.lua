require 'PRPGE_SettingsServer'
require 'PRPGE_ProgressionServer'
-- Project RPG Expanded v0.9.4 ring OR unlock paths.
-- Protect NEW node purchases on the server, spending REAL Project RPG SP.
local R=require 'PRPGE_CircularReflow'
local A=require 'PRPGE_AscensionCore'
local Original=require 'RPG_Server_Commands'
local State=require 'RPG_Server_State'
if not Original._PRPGE_CIRCULAR_V093 then
    local prior=Original.ToggleNode
    assert(type(prior)=='function','Project RPG original ToggleNode missing')
    Original.ToggleNode=function(player,args)
        local id=type(args)=='table' and args.nodeId or nil
        if A.RETIRED[id] then return end
        if not R.IsOurs(id) then return prior(player,args) end
        local s=State.Ensure(player)
        if not s then return end
        s.nodes=s.nodes or {}
        -- No direct unpurchase; use Project RPG's original full reset.
        if not R.CanUnlock(id,s.nodes,R.AvailableSP(s),s.level) then return end
        return prior(player,args)
    end
    Original._PRPGE_CIRCULAR_V093=true
end
print('[PRPGE CIRCULAR] Original SP purchasing preserved; bidirectional ring OR / hybrid AND gates protected.')

require 'PRPGE_HybridFeaturesServer'

require 'PRPGE_MasteryResetsServer'
require 'PRPGE_ReworkMigration'
