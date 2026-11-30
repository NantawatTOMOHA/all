-- Survivor PDA 1.0.8: choose the exact item (player reports: a quest took the keychain with the keys, a trader may
-- take the useful car key). Right-click an item in the inventory: "Sell to <trader>" when a trader wants it, "Hand in:
-- <job>" when an active delivery job needs it. The request carries the chosen items' ids; the server takes those ones
-- first (if they are still in the survivor's inventory and of the right type) and fills the rest by its usual rule.
-- Only on a right-click, from the trader state the PDA already has (nothing per frame, no extra request).
local C={MAX=50}
local function TC() return PRPGE_TradersClient end
local function TD() return PRPGE_TradersData end
local function T(k,fb) local ok,s=pcall(getText,'UI_PRPGE_'..k);if ok and type(s)=='string' and s~='UI_PRPGE_'..k then return s end;return fb end
-- the item types that count for an asked type (Guns of Marz / look-alike groups)
local function counts(asked,full)
 if asked==full then return true end
 local D=TD();local g=D and D.SameOf and D.SameOf(asked)
 if g then for _,x in ipairs(g) do if x==full then return true end end end
 return false
end
-- the real items of the right-click (a stack is {items={first,first,second,...}}: its first entry repeats)
function C.Actual(items)
 local out={}
 if ISInventoryPane and ISInventoryPane.getActualItems then
  local ok,l=pcall(ISInventoryPane.getActualItems,items)
  if ok and type(l)=='table' then for _,it in ipairs(l) do out[#out+1]=it end;return out end
 end
 for _,v in ipairs(items or {}) do
  if type(v)=='table' and v.items then for i=2,#v.items do out[#out+1]=v.items[i] end else out[#out+1]=v end
 end
 return out
end
local function ids(list,n) local o={};for i=1,math.min(#list,n,C.MAX) do local ok,id=pcall(function() return list[i]:getID() end);if ok and id then o[#o+1]=id end end;return o end
-- what the menu offers for these items: {kind='sell'|'job', label, op, args}
function C.Offers(items)
 local tc=TC();local s=tc and tc.state;if not s or s.disabled then return {} end
 local list=C.Actual(items);if #list==0 then return {} end
 local full;local ok=pcall(function() full=list[1]:getFullType() end);if not ok or not full then return {} end
 local p=getSpecificPlayer and getSpecificPlayer(0);local K=PRPGE_PDAPicker
 local same={};for _,it in ipairs(list) do local okT,f=pcall(function() return it:getFullType() end);if okT and f==full and not (p and K and K.Held(p,it)) then same[#same+1]=it end end
 if #same==0 then return {} end
 local out={}
 for _,e in pairs(s.traders or {}) do
  if e.unlocked and not e.closed then
   for _,o in ipairs(e.buys or {}) do
    if (tonumber(o.left) or 0)<=0 and counts(o.item,full) then
     -- a want already filled: shown, not clickable (she asks again later)
     local name=tc.TraderName and tc.TraderName(e.id) or tostring(e.id)
     out[#out+1]={kind='full',label=string.format(T('ChooseFull','%s needs no more right now'),name),off=true}
    elseif counts(o.item,full) then
     local n=math.min(#same,tonumber(o.left) or 0)
     local name=tc.TraderName and tc.TraderName(e.id) or tostring(e.id)
     local label=string.format(T('ChooseSell','Sell to %s ($%s)'),name,tostring((tonumber(o.price) or 0)*n))
     if n>1 then label=label..' x'..n end
     out[#out+1]={kind='sell',label=label,op='Sell',args={tr=e.id,i=o.i,qty=n,ids=ids(same,n)}}
    end
   end
  end
 end
 for _,m in ipairs(s.active or {}) do
  if (m.kind=='deliver' or m.kind=='craft' or m.kind=='recover') and m.item and counts(m.item,full) then
   local title=tc.MissionTitle and tc.MissionTitle(m) or tostring(m.tid)
   out[#out+1]={kind='job',label=string.format(T('ChooseJob','Hand in: %s'),title),op='TurnIn',args={mid=m.mid,ids=ids(same,tonumber(m.n) or 1)}}
  end
 end
 return out
end
function C.Menu(playerNum,context,items)
 if not context or not items then return end
 local tc=TC();if not tc or not tc.Ask then return end
 local ok,offers=pcall(C.Offers,items);if not ok or #offers==0 then return end
 local root=context:addOption(T('ChooseMenu','Survivor PDA'),nil,nil)
 local sub=ISContextMenu and ISContextMenu.getNew and ISContextMenu:getNew(context)
 if sub and context.addSubMenu then
  context:addSubMenu(root,sub)
  for _,o in ipairs(offers) do if o.off then local opt=sub:addOption(o.label);if opt then opt.notAvailable=true end else sub:addOption(o.label,o,function(x) tc.Ask(x.op,x.args) end) end end
 else
  for _,o in ipairs(offers) do if o.off then local opt=context:addOption(o.label);if opt then opt.notAvailable=true end else context:addOption(o.label,o,function(x) tc.Ask(x.op,x.args) end) end end
 end
end
if Events and Events.OnFillInventoryObjectContextMenu then Events.OnFillInventoryObjectContextMenu.Add(C.Menu) end
PRPGE_TradeChoose=C
return C
