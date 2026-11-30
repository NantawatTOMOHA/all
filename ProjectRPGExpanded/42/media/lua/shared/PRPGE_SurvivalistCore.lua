-- v0.10.18: restrained early rewards; later specialization and mastery retain value.
-- Project RPG Expanded v0.9.8: Survivalist progression, one source of truth.
-- Numbers are fractional values: 0.15 means a 15 percent bonus.
local S={}
S.PREFIX='PRPGE_SV_'
S.REWARDS=require('PRPGE_NodeRework').CLASSES.SV
local numerals={'I','II','III','IV','V','VI','VII','VIII','IX','X','XI','XII'}
function S.Has(nodes,i)
    return type(nodes)=='table' and nodes[S.PREFIX..string.format('%02d',i)]==true
end
function S.Totals(nodes)
    local results={}
    for i=1,12 do
        if S.Has(nodes,i) then
            for _,entry in ipairs(S.REWARDS[i]) do
                results[entry.field]=(results[entry.field] or 0)+entry.value
            end
        end
    end
 require('PRPGE_FirstRingCore').AddClassTotals(nodes,'SV',results)
    return results
end
function S.SkillLines(nodes,skill)
    local lines={}
    for i=1,12 do
        if S.Has(nodes,i) then
            for _,entry in ipairs(S.REWARDS[i]) do
                for _,s in ipairs(entry.skills) do
                    if s==skill then
                        lines[#lines+1]='Survivalist '..numerals[i]..'  '..entry.text
                        break
                    end
                end
            end
        end
    end
    return lines
end
-- Cache immutable calculations; callers receive their own mutable result.
local Cache=require 'PRPGE_NodeCache'
local calculateTotals=S.Totals
S.Totals=function(nodes)
 return Cache.Copy(Cache.Memo(nodes,'totals_Survivalist',function() return calculateTotals(nodes) end))
end
return S
