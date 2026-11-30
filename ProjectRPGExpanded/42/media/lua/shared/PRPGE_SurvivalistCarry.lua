-- v0.10.18 compatibility helper. No early-node carry bonus or forced integer uplift.
local S={NODE='PRPGE_SV_12',BONUS=.10}
function S.HasNode(nodes) return type(nodes)=='table' and nodes[S.NODE]==true end
function S.Target(base,factor,on)
 local b=tonumber(base);local f=tonumber(factor) or 1
 if not b or b<1 then return f,nil,nil end
 local before=math.floor(b*f+.000001)
 local target=f+(on and S.BONUS or 0)
 return target,math.floor(b*target+.000001),before
end
return S
