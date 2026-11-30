-- Survivor PDA 1.0.9: the money every price, reward and the bank use: the game's own (a custom currency was planned and
-- removed before release; C.Spec always gives the game's money). Old notes on the idea follow.
-- (was: the money of the world and of each trader (player suggestion: a custom currency instead of
-- Base.Money). Prices, rewards and the bank stay in dollars; a currency is an item and its value in dollars (1 item =
-- value $). The default is the game's money: Base.Money = $1 and Base.MoneyBundle = $100, with change, exactly as
-- before. An admin sets the world's currency and, for any trader, her own (admin console > Traders > CURRENCY).
-- Kept in the world's mod data on the server; clients get a copy with the trader data (C.client).
local C={KEY='PRPGE_Currency',client=nil}
C.DEFAULT={item='Base.Money',value=1,bundle='Base.MoneyBundle',bundleValue=100}
local function authority() return not (isClient and isClient()) end
function C.Data()
 if authority() and ModData and ModData.getOrCreate then return ModData.getOrCreate(C.KEY) end
 return C.client or {}
end
local function clean(s)
 if type(s)~='table' or type(s.item)~='string' or s.item=='' or s.item==C.DEFAULT.item then return nil end
 local v=math.floor(tonumber(s.value) or 1);if v<1 then v=1 end
 return {item=s.item,value=v}
end
-- the currency a trader uses (nil: the world's)
-- 1.0.9 (before release): always the game's money - the custom currency was removed, and one a world stored is ignored
function C.Spec(tr) return C.DEFAULT end
function C.IsDefault(spec) return spec==nil or spec.item==C.DEFAULT.item end
local function list(inv,t)
 local out={};local ok,l=pcall(function() return inv:getAllTypeRecurse(t) end)
 if ok and l then for i=0,l:size()-1 do out[#out+1]=l:get(i) end end
 return out
end
-- dollars carried in that currency
function C.Value(p,spec)
 spec=spec or C.DEFAULT;local inv=p and p.getInventory and p:getInventory();if not inv then return 0 end
 if C.IsDefault(spec) then return #list(inv,C.DEFAULT.item)+#list(inv,C.DEFAULT.bundle)*C.DEFAULT.bundleValue end
 return #list(inv,spec.item)*spec.value
end
local function remove(it)
 local c=it:getContainer();if not c then return false end
 c:Remove(it);if sendRemoveItemFromContainer then pcall(sendRemoveItemFromContainer,c,it) end
 return true
end
local function give(p,t,n)
 local inv=p:getInventory();local given=0
 for _=1,n do
  local ok,it=pcall(function() return inv:AddItem(t) end)
  if ok and it then given=given+1;if sendAddItemToContainer then pcall(sendAddItemToContainer,inv,it) end end
 end
 return given
end
C.Give=give
-- pays that many dollars (a custom currency: to the nearest whole item)
function C.Pay(p,amount,spec)
 spec=spec or C.DEFAULT;amount=math.floor(tonumber(amount) or 0);if amount<=0 or not p then return 0 end
 if C.IsDefault(spec) then
  local nb=math.floor(amount/C.DEFAULT.bundleValue);give(p,C.DEFAULT.bundle,nb);give(p,C.DEFAULT.item,amount-nb*C.DEFAULT.bundleValue);return amount
 end
 local n=math.floor(amount/spec.value+.5);give(p,spec.item,n);return n*spec.value
end
-- takes that many dollars (a custom currency: whole items, rounded up); false when not enough is carried
function C.Charge(p,amount,spec)
 spec=spec or C.DEFAULT;amount=math.floor(tonumber(amount) or 0);if amount<=0 then return true end
 if C.Value(p,spec)<amount then return false end
 local inv=p:getInventory()
 if C.IsDefault(spec) then
  local need=amount
  local bills=list(inv,C.DEFAULT.item);local bv=C.DEFAULT.bundleValue
  -- the bills that are not needed for change first: whole bundles cover what the bills do not
  local useB=math.min(#bills,need);local paid=0
  for k=1,useB do if remove(bills[k]) then need=need-1;paid=paid+1 end end
  if need>0 then
   local bundles=list(inv,C.DEFAULT.bundle);local nb=math.ceil(need/bv);local took=0
   for k=1,math.min(nb,#bundles) do if remove(bundles[k]) then took=took+1 end end
   if took*bv<need then C.Pay(p,paid+took*bv);return false end   -- not all could be taken: everything back
   if took*bv>need then give(p,C.DEFAULT.item,took*bv-need) end
  end
  return true
 end
 local n=math.ceil(amount/spec.value);local items=list(inv,spec.item);if #items<n then return false end
 for k=1,n do remove(items[k]) end
 return true
end
-- a money gift (a mail to claim) of that many dollars in that currency
function C.Gift(amount,spec)
 spec=spec or C.DEFAULT;amount=math.floor(tonumber(amount) or 0);local g={}
 if amount<=0 then return g end
 if C.IsDefault(spec) then
  local nb=math.floor(amount/C.DEFAULT.bundleValue);local nc=amount-nb*C.DEFAULT.bundleValue
  if nb>0 then g[#g+1]={t=C.DEFAULT.bundle,n=nb} end;if nc>0 then g[#g+1]={t=C.DEFAULT.item,n=nc} end;return g
 end
 g[1]={t=spec.item,n=math.max(1,math.floor(amount/spec.value+.5))};return g
end
-- the admin's choice (server): tr nil = the world; item nil or Base.Money = back to the game's money
function C.Set(tr,item,value)
 local d=C.Data();local s=nil
 if type(item)=='string' and item~='' and item~=C.DEFAULT.item then s={item=item,value=math.max(1,math.min(100000,math.floor(tonumber(value) or 1)))} end
 if tr then d.traders=type(d.traders)=='table' and d.traders or {};d.traders[tr]=s else d.world=s end
 return true
end
PRPGE_Currency=C
return C
