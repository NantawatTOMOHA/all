-- Survivor PDA 1.0.12 (user): live TRADES between two online survivors through the PDA contacts. The rules both the
-- server and the PDA page use: what is carried (the main inventory and what its bags / keyrings hold), what can be
-- offered (never what is in the hands, worn, on the belt, a bag with things in it, the money items - money goes in
-- the money box - or the survivor's only PDA), how an item is described to the other survivor and how alike items
-- are grouped on the page.
local D={MAX_ITEMS=40,INVITE_MS=60000,IDLE_MS=900000,SWAP_MS=3200,MONEY_MAX=10000000,SCAN_CAP=1500,DEPTH=3,
 MONEY={['Base.Money']=true,['Base.MoneyBundle']=true},PDA={['Base.PRPGE_SurvivorPDA']=true}}
local function q(f) local ok,v=pcall(f);return ok and v==true end
function D.Full(it) local ok,t=pcall(function() return it:getFullType() end);return ok and t and tostring(t) or nil end
function D.ID(it) local ok,id=pcall(function() return it:getID() end);return ok and tonumber(id) or nil end
-- 1.0.12 (Martial Arts - V3): its hidden fists weapon is no item to trade, list or sell (it never shows in the inventory)
D.FAKE={['SenatorMartialArts.BoxingHands']=true}
-- every item carried, bags included (at most D.SCAN_CAP items, D.DEPTH bags deep); f(item)
function D.Walk(p,f)
 local inv=p and p.getInventory and p:getInventory();if not inv then return 0 end
 local n=0
 local function walk(c,depth)
  local ok,items=pcall(function() return c:getItems() end);if not ok or not items then return end
  for i=0,items:size()-1 do
   if n>=D.SCAN_CAP then return end
   local it=items:get(i)
   if it and not D.FAKE[D.Full(it) or ''] then
    n=n+1;f(it)
    if depth<D.DEPTH and instanceof and instanceof(it,'InventoryContainer') then
     local okC,ic=pcall(function() return it:getItemContainer() end);if okC and ic then walk(ic,depth+1) end
    end
   end
  end
 end
 walk(inv,0);return n
end
-- the items carried by id, and how many PDAs
function D.Index(p)
 local by,pdas={},0
 D.Walk(p,function(it) local id=D.ID(it);if id then by[id]=it end;if D.PDA[D.Full(it) or ''] then pdas=pdas+1 end end)
 return by,pdas
end
-- why an item cannot be offered (nil: it can)
function D.Why(p,it,pdas)
 local t=D.Full(it);if not t then return 'bad' end
 if D.MONEY[t] then return 'money' end
 if D.PDA[t] and (pdas or 2)<=1 then return 'pda' end
 if q(function() return p:isEquipped(it) end) or q(function() return it:isEquipped() end) then return 'hands' end
 if q(function() return p:getWornItems():contains(it) end) then return 'worn' end
 if q(function() return p:isAttachedItem(it) end) or q(function() return it:getAttachedSlot()>-1 end) then return 'attached' end
 if instanceof and instanceof(it,'InventoryContainer') and q(function() return it:getItemContainer():isEmpty()==false end) then return 'full' end
 return nil
end
-- what the other survivor sees of an item
function D.Desc(it)
 local d={id=D.ID(it),t=D.Full(it)}
 pcall(function() d.n=tostring(it:getDisplayName()) end)
 pcall(function() d.cn=it:isCustomName()==true or nil end)
 pcall(function() local m=it:getConditionMax();if m and m>0 then local c=math.floor(it:getCondition()/m*100+.5);if c<100 then d.c=c end end end)
 pcall(function() if it:IsDrainable() then local c=math.floor(it:getCurrentUsesFloat()*100+.5);d.c=c<100 and c or nil end end)
 pcall(function() local md=it:getModData();local f=md and tonumber(md.PRPGEForge);if f and f>0 then d.f=math.floor(f) end end)
 return d
end
function D.Key(d) return tostring(d.t)..'|'..tostring(d.n)..'|'..tostring(d.c or '')..'|'..tostring(d.f or '') end
-- alike items in one group {key, d, ids, n}, in the order first seen
function D.Group(list)
 local out,by={},{}
 for _,d in ipairs(list or {}) do
  local k=D.Key(d);local g=by[k]
  if not g then g={key=k,d=d,ids={},n=0};by[k]=g;out[#out+1]=g end
  g.ids[#g.ids+1]=d.id;g.n=g.n+1
 end
 return out
end
function D.Money(n) n=math.floor(tonumber(n) or 0);if n~=n or n<0 then return 0 end;return math.min(D.MONEY_MAX,n) end
-- 1.0.12 (player report: "one stays home, the other loots and trades it all back without going home"): the COURIER FEE.
-- Free while both survivors are near each other (c.free tiles: the same house, base or a few houses around); farther
-- away each side pays for what it sends: c.base + c.kg a kg of its items, times the distance tier, plus c.pct of the
-- money it sends. Whole dollars. Returns the fee and the tier (0 = free, near).
D.FEE_TIERS={{300,1},{1000,2},{math.huge,3}}
function D.Weight(it)
 local ok,w=pcall(function() return it:getActualWeight() end);if ok and tonumber(w) then return math.max(0,tonumber(w)) end
 local ok2,w2=pcall(function() return it:getWeight() end);return ok2 and tonumber(w2) and math.max(0,tonumber(w2)) or 0
end
function D.Tier(dist,free)
 dist=tonumber(dist) or math.huge;if dist<=(tonumber(free) or 0) then return 0 end
 for _,t in ipairs(D.FEE_TIERS) do if dist<=t[1] then return t[2] end end
 return D.FEE_TIERS[#D.FEE_TIERS][2]
end
function D.Fee(n,kg,money,dist,c)
 c=c or {};local m=D.Tier(dist,c.free);if m==0 then return 0,0 end
 local f=0
 if (tonumber(n) or 0)>0 then f=((tonumber(c.base) or 0)+(tonumber(c.kg) or 0)*math.max(0,tonumber(kg) or 0))*m end
 if (tonumber(money) or 0)>0 then f=f+(tonumber(money) or 0)*(tonumber(c.pct) or 0)/100 end
 return math.max(0,math.floor(f+.5)),m
end
PRPGE_PlayerTradeData=D
return D
