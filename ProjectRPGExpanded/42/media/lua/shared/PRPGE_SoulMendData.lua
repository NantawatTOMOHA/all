-- Survivor PDA 1.0.12 (user): SOUL MENDING, the second tab of the FORGE (Bank > FORGE). The author's Evil Souls
-- (RPGSkillTree.Evil_Soul, the Soul Collector drop) repaired a weapon from its right-click menu; that menu is gone (only
-- the forge upgrades weapons), so the souls work here, with a chance:
--   REPAIR   the weapon back to its whole condition: souls and money by its forge level (+0 .. +10)
--   REROLL   any of its bonus slots (+5 / +7 / +10, the forge's random bonuses): a new bonus of its own pool, never one
--            it already has; each slot costs more souls and money the higher it is (+10 the most)
-- Every choice adds its cost AND lowers the chance (user: "more active things, more levels: everything counts"); a
-- failure takes the money and the souls and changes nothing. Shared: the server decides (server/PRPGE_BankSoulMend.lua),
-- the page shows the same quote (client/PRPGE_PDASoulMend.lua).
local FD=require 'PRPGE_ForgeData'
local M={}
M.SOUL_ITEM='RPGSkillTree.Evil_Soul'
-- by forge level 0 .. 10 (index level + 1)
M.REPAIR_SOULS={1,1,2,2,3,4,5,6,8,10,12}
M.REPAIR_PRICE={100,150,250,400,600,900,1300,1800,2500,3500,5000}
M.BASE_OK={.95,.94,.93,.91,.89,.86,.83,.80,.76,.72,.68}   -- the chance with one choice, by the weapon's level
-- by bonus slot (+5, +7, +10)
M.REROLL_SOULS={4,7,12}
M.REROLL_PRICE={1500,4000,10000}
M.REROLL_RISK={.10,.15,.22}   -- what each reroll takes off the chance
M.REPAIR_RISK=.04            -- a repair taken WITH rerolls takes a little more
M.MIN_OK=.10
local function lvl(f) return math.max(0,math.min(FD.MAX,math.floor(tonumber(f) or 0))) end
-- what a mend costs and its chance: f = forge level, repair = true / false, steps = the slots rerolled (1 .. 3);
-- pp / sp = the server's price / souls percent
function M.Quote(f,repair,steps,pp,sp)
 f=lvl(f);pp=(tonumber(pp) or 100)/100;sp=(tonumber(sp) or 100)/100
 local price,souls,risk,n=0,0,0,0
 if repair then price=price+M.REPAIR_PRICE[f+1];souls=souls+M.REPAIR_SOULS[f+1];n=n+1 end
 for _,s in ipairs(steps or {}) do s=math.floor(tonumber(s) or 0)
  if M.REROLL_SOULS[s] then price=price+M.REROLL_PRICE[s];souls=souls+M.REROLL_SOULS[s];risk=risk+M.REROLL_RISK[s];n=n+1 end
 end
 if repair and n>1 then risk=risk+M.REPAIR_RISK end
 local ok=math.max(M.MIN_OK,M.BASE_OK[f+1]-risk);if n==0 then ok=0 end
 return {price=math.floor(price*pp+.5),souls=math.floor(souls*sp+.5),ok=ok,n=n}
end
-- the weapon's three bonus slots: {at=5/7/10, step=1..3, key=its bonus or nil, on=its level reached, alt=other bonuses it could get}
function M.Slots(item)
 local have=FD.Perks(item);local f=FD.Level(item);local out={}
 for i,m in ipairs(FD.PERK_AT) do
  local k=have[tostring(m)];if k and not FD.PERKS[k] then k=nil end
  local alt=0
  if k then local used={};for _,v in pairs(have) do used[v]=true end
   for _,c in ipairs(FD.PoolOf(item)) do if not used[c] and FD.PerkFits(item,c) then alt=alt+1 end end end
  out[i]={at=m,step=i,key=k,on=f>=m,alt=alt}
 end
 return out
end
-- a new bonus for slot `at` (r: 0 .. 1): from the weapon's own pool, never one of its bonuses (that slot's included)
-- (used: the bonuses taken so far, when several slots are rerolled at once - no two the same)
function M.Reroll(item,at,r,used)
 if not used then used={};for _,v in pairs(FD.Perks(item)) do used[v]=true end end
 local list={};for _,c in ipairs(FD.PoolOf(item)) do if not used[c] and FD.PerkFits(item,c) then list[#list+1]=c end end
 if #list==0 then return nil end
 return list[math.min(#list,math.floor((tonumber(r) or 0)*#list)+1)]
end
-- whether the weapon needs a repair (condition under its most)
function M.Worn(item)
 local okC,c=pcall(function() return item:getCondition() end);local okM,m=pcall(function() return item:getConditionMax() end)
 return okC and okM and tonumber(c) and tonumber(m) and c<m or false
end
-- the build-up the page plays (and the server waits for before it changes the weapon), seconds
function M.Dur(n) return 2.2+.35*math.max(1,tonumber(n) or 1) end
PRPGE_SoulMendData=M
return M
