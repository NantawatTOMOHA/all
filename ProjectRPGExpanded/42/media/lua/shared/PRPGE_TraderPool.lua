-- v0.10.72: what each trader sells and wants, editable by an admin in game (PDA settings >
-- Trader stock). The shipped lists in PRPGE_TradersData are the defaults; an edited list is
-- stored in the world (server ModData PRPGE_TraderPools) and replaces that trader's list.
-- Entry for sale:  {item='Module.Type', price=<base $>, stock={min,max}, tier=<level 1-5>}
-- Entry wanted:    {item='Module.Type', price=<$ paid>, want={min,max}}
-- Every change raises that trader's revision, so her shop restocks from the new list.
local T=require 'PRPGE_TradersData'
local P={MAX=60,PRICE=100000,QTY=999,DEFAULT={sells={},buys={}},rev={},custom={}}
local function copyEntry(e,kind)
 local c={item=e.item,price=e.price}
 if kind=='sells' then c.stock={e.stock[1],e.stock[2]};c.tier=e.tier or 1 else c.want={e.want[1],e.want[2]} end
 return c
end
function P.Copy(list,kind) local out={};for i,e in ipairs(list or {}) do out[i]=copyEntry(e,kind) end;return out end
for id in pairs(T.TRADERS) do
 P.DEFAULT.sells[id]=P.Copy(T.SELLS[id],'sells');P.DEFAULT.buys[id]=P.Copy(T.BUYS[id],'buys')
end
local function int(v) v=tonumber(v);return v and v==v and v~=math.huge and v~=-math.huge and v==math.floor(v) and v or nil end
-- nil when the entry is fine, else a reason key (UI_PRPGE_TrPool<reason>).
function P.Check(e,kind)
 if type(e)~='table' or type(e.item)~='string' or not e.item:match('^[%w_%-]+%.[%w_%-%.]+$') or #e.item>120 then return 'BadItem' end
 local price=int(e.price);if not price or price<1 or price>P.PRICE then return 'BadPrice' end
 local q=kind=='sells' and e.stock or e.want
 if type(q)~='table' then return 'BadAmount' end
 local lo,hi=int(q[1]),int(q[2])
 if not lo or not hi or lo<0 or hi<1 or lo>hi or hi>P.QTY then return 'BadAmount' end
 if kind=='sells' then local t=int(e.tier);if not t or t<1 or t>5 then return 'BadTier' end end
 return nil
end
function P.CheckList(list,kind)
 if type(list)~='table' then return 'BadList' end
 local n=#list;if n<1 then return 'Empty' end;if n>P.MAX then return 'TooMany' end
 local seen={}
 for i=1,n do
  local why=P.Check(list[i],kind);if why then return why,i end
  if seen[list[i].item] then return 'Duplicate',i end;seen[list[i].item]=true
 end
 return nil
end
function P.Rev(id) return P.rev[id] or 0 end
function P.Custom(id) return P.custom[id]==true end
-- Puts the stored lists in place (nil / missing = the shipped list). data={rev={id=n},pools={id={sells=,buys=}}}
function P.Apply(data)
 data=type(data)=='table' and data or {}
 local pools=type(data.pools)=='table' and data.pools or {}
 for id in pairs(T.TRADERS) do
  local o=pools[id]
  local okS=type(o)=='table' and P.CheckList(o.sells,'sells')==nil
  local okB=type(o)=='table' and P.CheckList(o.buys,'buys')==nil
  T.SELLS[id]=P.Copy(okS and o.sells or P.DEFAULT.sells[id],'sells')
  T.BUYS[id]=P.Copy(okB and o.buys or P.DEFAULT.buys[id],'buys')
  P.custom[id]=(okS or okB) or nil
  P.rev[id]=int(type(data.rev)=='table' and data.rev[id]) or 0
 end
end
function P.Snapshot()
 local out={traders={}}
 for _,id in ipairs(T.ORDER) do
  local t=T.Get(id)
  if t then out.traders[#out.traders+1]={id=id,name=t.name,active=t.active==true,custom=P.Custom(id),rev=P.Rev(id),
   sells=P.Copy(T.SELLS[id],'sells'),buys=P.Copy(T.BUYS[id],'buys')} end
 end
 return out
end
PRPGE_TraderPool=P
return P
