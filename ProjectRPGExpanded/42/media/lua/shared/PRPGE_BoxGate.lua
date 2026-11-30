-- Survivor PDA 1.0.12 (Workshop report: skill points of the first levels turned into Mystery Boxes, then the survivor
-- killed off and the trick repeated): buying a Mystery Box with skill points needs at least one trader unlocked (her node
-- of the skill tree), unless the world switches the rule off (BoxSPNeedsTrader) or plays without the skill tree.
local G={}
local function cfg(k,d) local ok,S=pcall(require,'PRPGE_Settings');if not (ok and type(S)=='table' and S.Get) then return d end;local v=S.Get(k);if v==nil then return d end;return v end
function G.Need() return cfg('BoxSPNeedsTrader',true)~=false and cfg('SkillTreeEnabled',true)~=false end
-- the trader nodes a survivor owns (count)
function G.Traders(state)
 local nodes=type(state)=='table' and state.nodes;if type(nodes)~='table' then return 0 end
 local ok,T=pcall(require,'PRPGE_TradersData');if not (ok and type(T)=='table' and T.ORDER and T.Get) then return 0 end
 local n=0;for _,id in ipairs(T.ORDER) do local t=T.Get(id);if t and t.node and nodes[t.node]==true then n=n+1 end end
 return n
end
function G.Open(state) if not G.Need() then return true end;return G.Traders(state)>0 end
PRPGE_BoxGate=G
return G
