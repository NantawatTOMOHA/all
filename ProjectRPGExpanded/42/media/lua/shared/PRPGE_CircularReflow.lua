-- Project RPG Expanded v0.10.13: shared graph/layout transform.
-- Does not overwrite or replace the installed node registry/reward definitions.
local R=require 'PRPGE_CircularRegistry'
if R._PRPGE_REFLOW_1013 then return R end
-- v0.10.13: Reflow only coordinates, never change node IDs or purchases.
-- Exactly 8 equally-spaced spokes, 3 circle junctions, and 8 hybrid paths.
local PRPGE_DIRECTIONS = {'VG','MK','SH','TC','MD','SV','EN','SC'}
local PRPGE_DISTANCE = 136
local PRPGE_PI = math.pi
local function PRPGE_angle(index)
    return PRPGE_PI/2 - (index-1)*PRPGE_PI/4
end
local function PRPGE_xy(radius,theta)
    return math.floor(radius*math.cos(theta)+0.5), math.floor(radius*math.sin(theta)+0.5)
end
for i,code in ipairs(PRPGE_DIRECTIONS) do
    for stage=1,12 do
        local n = assert(R.NODES[string.format('PRPGE_%s_%02d',code,stage)])
        n.x,n.y = PRPGE_xy(stage*PRPGE_DISTANCE,PRPGE_angle(i))
        n.track = code
    end
end
local PRPGE_layers={{ring=1,stage=3,count=1},{ring=2,stage=6,count=3},{ring=3,stage=9,count=5}}
for _,layer in ipairs(PRPGE_layers) do
    for i,a in ipairs(PRPGE_DIRECTIONS) do
        local b=PRPGE_DIRECTIONS[i % #PRPGE_DIRECTIONS+1]
        for k=1,layer.count do
            local node=assert(R.NODES[string.format('PRPGE_R%d_%s_%s_%02d',layer.ring,a,b,k)])
            node.x,node.y=PRPGE_xy(PRPGE_DISTANCE*layer.stage,
                PRPGE_angle(i)-(PRPGE_PI/4)*(k/(layer.count+1)))
            node.track=a
            node.neighbor=b
        end
    end
end
for i,a in ipairs(PRPGE_DIRECTIONS) do
    local b=PRPGE_DIRECTIONS[i % #PRPGE_DIRECTIONS+1]
    for code,pair in pairs(R.HYBRIDS) do
        if pair.a==a and pair.b==b then
            local theta=PRPGE_angle(i)-PRPGE_PI/8
            for stage=1,6 do
                local node=assert(R.NODES[string.format('PRPGE_%s_HY_%02d',code,stage)])
                node.x,node.y=PRPGE_xy(1780+(stage-1)*114,theta)
                node.track=code
            end
        end
    end
end
-- Navigation junctions have three routes: the previous radial node,
-- the left circular segment, and the right circular segment.
-- Importantly, the continuation node immediately after a junction
-- uses the purchased junction as its actual predecessor.
-- Preserve later RPG-level gates and the original 1 SP per node.
for _,code in ipairs(PRPGE_DIRECTIONS) do
    for _,stage in ipairs({3,6,9}) do
        local parent=string.format('PRPGE_%s_%02d',code,stage)
        local forward=assert(R.NODES[string.format('PRPGE_%s_%02d',code,stage+1)])
        forward.parents={parent}
        forward.anyParents=nil
        forward.forwardFromJunction=true
    end
end
R.LAYOUT_VERSION='0.10.24'
R.LAYOUT_RADIUS=2380

-- Reconcile the logical ring connections on all copies of the registry.
-- The client display and server purchase authority share this single table.
local function cid(code,stage)
    return string.format('PRPGE_%s_%02d',code,stage)
end
local function rid(layer,a,b,idx)
    return string.format('PRPGE_R%d_%s_%s_%02d',layer,a,b,idx)
end
for _,layer in ipairs(PRPGE_layers) do
    for i,a in ipairs(PRPGE_DIRECTIONS) do
        local b=PRPGE_DIRECTIONS[i % #PRPGE_DIRECTIONS + 1]
        local prev=PRPGE_DIRECTIONS[i==1 and #PRPGE_DIRECTIONS or (i-1)]
        local opts={}
        local hub=assert(R.NODES[cid(a,layer.stage)])
        hub.parents=nil
        hub.anyParents={cid(a,layer.stage-1),rid(layer.ring,prev,a,layer.count),rid(layer.ring,a,b,1)}
        for k=1,layer.count do
            local n=assert(R.NODES[rid(layer.ring,a,b,k)])
            n.parents=nil
            n.anyParents={k==1 and cid(a,layer.stage) or rid(layer.ring,a,b,k-1),
                k==layer.count and cid(b,layer.stage) or rid(layer.ring,a,b,k+1)}
        end
    end
end
function R.IsLevelBlocked() return false end


-- Eight prestige professions, each reached from either adjacent hybrid Mastery.
R.ORDER[#R.ORDER+1]='PRPGE_PP_ST_GS_02';R.NODES['PRPGE_PP_ST_GS_02']={["id"]="PRPGE_PP_ST_GS_02",["x"]=1662,["y"]=1662,["kind"]="prestige",["track"]="ST_GS",["stage"]=2,["image"]="PRPGE_VG_04.png",["anyParents"]={[1]="PRPGE_ST_HY_06",[2]="PRPGE_GS_HY_06"}}
R.ORDER[#R.ORDER+1]='PRPGE_PP_GS_RC_02';R.NODES['PRPGE_PP_GS_RC_02']={["id"]="PRPGE_PP_GS_RC_02",["x"]=2350,["y"]=0,["kind"]="prestige",["track"]="GS_RC",["stage"]=2,["image"]="PRPGE_MK_04.png",["anyParents"]={[1]="PRPGE_GS_HY_06",[2]="PRPGE_RC_HY_06"}}
R.ORDER[#R.ORDER+1]='PRPGE_PP_RC_CM_02';R.NODES['PRPGE_PP_RC_CM_02']={["id"]="PRPGE_PP_RC_CM_02",["x"]=1662,["y"]=-1662,["kind"]="prestige",["track"]="RC_CM",["stage"]=2,["image"]="PRPGE_SH_04.png",["anyParents"]={[1]="PRPGE_RC_HY_06",[2]="PRPGE_CM_HY_06"}}
R.ORDER[#R.ORDER+1]='PRPGE_PP_CM_WM_02';R.NODES['PRPGE_PP_CM_WM_02']={["id"]="PRPGE_PP_CM_WM_02",["x"]=0,["y"]=-2350,["kind"]="prestige",["track"]="CM_WM",["stage"]=2,["image"]="PRPGE_TC_12.png",["anyParents"]={[1]="PRPGE_CM_HY_06",[2]="PRPGE_WM_HY_06"}}
R.ORDER[#R.ORDER+1]='PRPGE_PP_WM_FE_02';R.NODES['PRPGE_PP_WM_FE_02']={["id"]="PRPGE_PP_WM_FE_02",["x"]=-1662,["y"]=-1662,["kind"]="prestige",["track"]="WM_FE",["stage"]=2,["image"]="PRPGE_MD_04.png",["anyParents"]={[1]="PRPGE_WM_HY_06",[2]="PRPGE_FE_HY_06"}}
R.ORDER[#R.ORDER+1]='PRPGE_PP_FE_SW_02';R.NODES['PRPGE_PP_FE_SW_02']={["id"]="PRPGE_PP_FE_SW_02",["x"]=-2350,["y"]=0,["kind"]="prestige",["track"]="FE_SW",["stage"]=2,["image"]="PRPGE_SV_05.png",["anyParents"]={[1]="PRPGE_FE_HY_06",[2]="PRPGE_SW_HY_06"}}
R.ORDER[#R.ORDER+1]='PRPGE_PP_SW_MR_02';R.NODES['PRPGE_PP_SW_MR_02']={["id"]="PRPGE_PP_SW_MR_02",["x"]=-1662,["y"]=1662,["kind"]="prestige",["track"]="SW_MR",["stage"]=2,["image"]="PRPGE_EN_10.png",["anyParents"]={[1]="PRPGE_SW_HY_06",[2]="PRPGE_MR_HY_06"}}
R.ORDER[#R.ORDER+1]='PRPGE_PP_MR_ST_02';R.NODES['PRPGE_PP_MR_ST_02']={["id"]="PRPGE_PP_MR_ST_02",["x"]=0,["y"]=2350,["kind"]="prestige",["track"]="MR_ST",["stage"]=2,["image"]="PRPGE_SC_06.png",["anyParents"]={[1]="PRPGE_MR_HY_06",[2]="PRPGE_ST_HY_06"}}
R.LAYOUT_RADIUS=2600
require('PRPGE_HybridFeatures').Attach(R)
require('PRPGE_NodeIcons').Apply(R)
-- v0.10.57: eight trader nodes (1 SP each), one per class. Owning one unlocks that trader
-- on the PDA. v0.10.58: each sits outward from the mixed node of the first ring between
-- the class and the next one (same angle, all at the same radius), bought after it.
do
 local TD=require 'PRPGE_TradersData'
 for i,code in ipairs(PRPGE_DIRECTIONS) do
  local id='PRPGE_TR_'..code
  if not R.NODES[id] then
   local x,y=PRPGE_xy(TD.NODE_RADIUS,PRPGE_angle(i)-PRPGE_PI/8)
   R.NODES[id]={id=id,parents={TD.TRADERS[code].mix},x=x,y=y,kind='trader',track=code,stage=1,label='TRADER',image='PRPGE_Trader_'..code..'.png'}
   R.ORDER[#R.ORDER+1]=id
  end
 end
end
-- v0.10.92: a higher rank needs the one before it. A class Mastery (XII) needs that class's Proficiency (VI), so
-- coming in at IX from a ring never skips it; a prestige profession needs the Masteries of both hybrids next to it.
for _,code in ipairs(PRPGE_DIRECTIONS) do
 local m=R.NODES[cid(code,12)];m.parents={cid(code,11),cid(code,6)};m.needsRank=cid(code,6)
end
for _,id in ipairs(R.ORDER) do
 local n=R.NODES[id]
 if n and n.kind=='prestige' and n.anyParents then n.parents={n.anyParents[1],n.anyParents[2]};n.anyParents=nil end
end
R._PRPGE_REFLOW_1013=true
return R
