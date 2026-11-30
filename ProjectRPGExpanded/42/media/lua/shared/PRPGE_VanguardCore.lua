-- v0.10.18: restrained early rewards; later specialization and mastery retain value.
-- Project RPG Expanded v0.9.7: Vanguard live gameplay bonus definitions.
-- One canonical declaration drives BOTH effect totals AND player Skills tooltip.
local V={}
V.PREFIX='PRPGE_VG_'
-- name / mechanical field / percentage / vanilla skill tooltip locations
V.REWARDS=require('PRPGE_NodeRework').CLASSES.VG
function V.Has(nodes,number)
    return type(nodes)=='table' and nodes[V.PREFIX..string.format('%02d',number)] == true
end
function V.GetNodes(player)
    local md=player and player.getModData and player:getModData() or nil
    local state=md and md.RPGSkillTree or nil
    local localState=RPG_ClientState and RPG_ClientState.state or nil
    if player and player.isLocalPlayer and localState and type(localState.nodes)=='table' then
        local ok,isLocal=pcall(function() return player:isLocalPlayer() end)
        if ok and isLocal then return localState.nodes end
    end
    return state and state.nodes or nil
end
function V.Totals(nodes)
    local total={axeXP=0,bluntXP=0,swingSave=0,axeDamage=0,bluntDamage=0,
                 regen=0,carry=0,strengthXP=0,fitnessXP=0,healthRecovery=0}
    for i=1,12 do
        if V.Has(nodes,i) then
            for _,entry in ipairs(V.REWARDS[i]) do
                total[entry.field]=(total[entry.field] or 0)+entry.value
            end
        end
    end
 require('PRPGE_FirstRingCore').AddClassTotals(nodes,'VG',total)
    return total
end
function V.SkillLines(nodes,skill)
    local lines={}
    for i=1,12 do
        if V.Has(nodes,i) then
            for _,entry in ipairs(V.REWARDS[i]) do
                for _,s in ipairs(entry.skills) do
                    if s==skill then
                        lines[#lines+1]='Vanguard '..V.Roman(i)..'  '..entry.text
                        break
                    end
                end
            end
        end
    end
    return lines
end
local numerals={'I','II','III','IV','V','VI','VII','VIII','IX','X','XI','XII'}
function V.Roman(n) return numerals[n] or tostring(n) end
function V.WeaponKind(weapon)
    if not weapon or not WeaponCategory or not weapon.isOfWeaponCategory or
       not weapon.isRanged or weapon:isRanged() then return nil end
    if weapon.isBareHands and weapon:isBareHands() then return nil end
    if weapon:isOfWeaponCategory(WeaponCategory.AXE) then return 'axe' end
    if weapon:isOfWeaponCategory(WeaponCategory.BLUNT) then return 'blunt' end
    return nil
end
function V.Clamp(n,low,high)
    if n<low then return low elseif n>high then return high else return n end
end
-- Cache immutable calculations; callers receive their own mutable result.
local Cache=require 'PRPGE_NodeCache'
local calculateTotals=V.Totals
V.Totals=function(nodes)
 return Cache.Copy(Cache.Memo(nodes,'totals_Vanguard',function() return calculateTotals(nodes) end))
end
return V
