-- Survivor PDA 1.0.11 (user): a Mystery Box bought with OPEN NOW in the bank's box shop keeps the bank around it - the
-- reveal's continue key becomes OPEN ANOTHER with the box's price (bought from the account again, then rolled in the
-- same reveal), and closing the reveal leaves the PDA on the bank's box shop. The server still decides every box:
-- this only sends the bank's own BuyBox command (mode open). A refused purchase puts the reveal back on its last
-- result (never left waiting).
if isServer and isServer() and not (isClient and isClient()) then return {} end
require 'RPG_Client_RandomboxRevealUI'
local R=RPG_RandomboxRevealUI
local M={WAIT=8000}
if type(R)~='table' or R._PRPGE_BANK_AGAIN then return M end
R._PRPGE_BANK_AGAIN=true
local function ms() return getTimestampMs and getTimestampMs() or 0 end
local function bank() local ok,B=pcall(require,'PRPGE_PDABank');return ok and type(B)=='table' and B or nil end
local function T(k,fb) local ok,s=pcall(getText,'UI_PRPGE_'..k);if ok and type(s)=='string' and s~='UI_PRPGE_'..k then return s end;return fb end
local function money(n) local B=bank();if B and B.U and B.U.money then return B.U.money(n) end;return '$'..tostring(math.floor(tonumber(n) or 0)) end
local function balance() local B=bank();return tonumber(B and B.state and B.state.bal) or 0 end
-- the reveal that answers the bank's OPEN NOW knows the box (R.bankOpen is set by PRPGE_PDABank's B.OpenNow)
local accept=R.accept
function R:accept(payload)
 local o=R.bankOpen
 if o and type(payload)=='table' and tostring(payload.requestId or '')==tostring(o.rid or '') then
  if o.buy then self._bank={buy=o.buy,price=o.price} end   -- a box of the shop: OPEN ANOTHER
  self._back=o.back or 'boxes';self._bankAsk=nil   -- where closing the reveal goes: the box shop or the wheel
 end
 return accept(self,payload)
end
-- OPEN ANOTHER: the bank buys the same box again (its price from the account) and opens it in this reveal
function M.Again(self)
 local b=self._bank;local B=bank()
 if not b or not B or not b.buy or self._bankAsk or self.awaitingResult then return false end
 if self.stage~='reveal' and self.stage~='empty' then return false end
 if (tonumber(b.price) or 0)>balance() then if B.Status then B.Status(T('BankNoFunds','Not enough money in the bank'),false) end;return false end
 self._bankAsk=ms();self.stage='waiting';self.awaitingResult=true;self.began=ms();self.lastTick=-1;self.waitCount=1
 self.showSummary=false;self.summaryPage=1;self.requestId='bank-wait'
 B.lastBuy={id=b.buy,price=b.price};B.Ask('BuyBox',{id=b.buy,mode='open'})
 if B.Flush then pcall(B.Flush) end   -- 1.0.12: single player sends it now (the bank page is not drawn under the reveal)
 return true
end
-- 1.0.12: the label of the OPEN ANOTHER key (the reveal's two keys: PRPGE_BoxClient B.TwoKeys)
function M.Label(self) local b=self and self._bank;return T('BankBoxAgain','OPEN ANOTHER')..'  '..money(b and b.price or 0) end
function M.Back(self)
 if self._bankAsk then self._bankAsk=nil;self.stage='reveal';self.awaitingResult=false end
end
local cont=R.onContinue
function R:onContinue()
 -- a box won on the wheel: no more boxes from here (user) - the key goes back to the wheel
 if self._back=='wheel' then if self.stage=='reveal' or self.stage=='empty' then self:onCloseX() end;return false end
 if self._bank then return M.Again(self) end;return cont(self)
end
-- the key's own label for a bank box (drawn over the original one: the same rectangle)
local render=R.render
function R:render(...)
 local r=render(self,...)
 local b=self._bank
 if self._back=='wheel' and (self.stage=='reveal' or self.stage=='empty') and self.buttonRects then
  pcall(function()
   local _,_,_,_,sx,sy,sw,sh=self:buttonRects()
   self:drawRect(sx,sy,sw,sh,1,0.48,0.30,0.09);self:drawRectBorder(sx,sy,sw,sh,1,1,0.78,0.37)
   local s=T('CZ_w_c_backwheel','BACK TO THE WHEEL');local tm=getTextManager();local f=UIFont.Medium;local w=tm:MeasureStringX(f,s)
   if w>sw-12 then f=UIFont.Small;w=tm:MeasureStringX(f,s) end
   self:drawText(s,sx+(sw-w)/2,sy+(sh-tm:MeasureStringY(f,s))/2,1,0.95,0.80,1,f)
  end)
 end
 if b and M.SINGLE_KEY and (self.stage=='reveal' or self.stage=='empty') and self.buttonRects then   -- 1.0.12: drawn as one of the two keys now
  local ok=pcall(function()
   local _,_,_,_,sx,sy,sw,sh=self:buttonRects()
   local can=(tonumber(b.price) or 0)<=balance() and not self._bankAsk
   if can then self:drawRect(sx,sy,sw,sh,1,0.48,0.30,0.09);self:drawRectBorder(sx,sy,sw,sh,1,1,0.78,0.37)
   else self:drawRect(sx,sy,sw,sh,1,0.19,0.21,0.24);self:drawRectBorder(sx,sy,sw,sh,0.65,0.50,0.51,0.54) end
   local s=T('BankBoxAgain','OPEN ANOTHER')..'  '..money(b.price)
   local tm=getTextManager();local f=UIFont.Medium;local w=tm:MeasureStringX(f,s)
   if w>sw-12 then f=UIFont.Small;w=tm:MeasureStringX(f,s) end
   local c=can and {1,0.95,0.80} or {0.68,0.70,0.72}
   self:drawText(s,sx+(sw-w)/2,sy+(sh-tm:MeasureStringY(f,s))/2,c[1],c[2],c[3],1,f)
  end)
  if not ok then self._bank=nil end
 end
 -- an answer that never came (the bank refused or the server was busy): back to the last result
 if self._bankAsk and ms()-self._bankAsk>M.WAIT then M.Back(self) end
 return r
end
-- closing the reveal: back to the bank's box shop
local closeX=R.onCloseX
function R:onCloseX()
 local back=self._back
 local r=closeX(self)
 if back then
  local B=bank();if B then B.view=back=='wheel' and 'casino' or 'boxes' end
  if back=='wheel' then local okC,CZ=pcall(require,'PRPGE_PDACasino');if okC and type(CZ)=='table' then CZ.game='wheel' end end
  local okP,PDA=pcall(require,'PRPGE_PDA');if okP and type(PDA)=='table' then PDA.Tab='bank' end
 end
 return r
end
-- a refused purchase (not enough money, box no longer sold...): the reveal shows its last result again
do
 local B=bank()
 if B and type(B.HANDLERS)=='table' and type(B.HANDLERS.Result)=='function' then
  local result=B.HANDLERS.Result
  B.HANDLERS.Result=function(a)
   if type(a)=='table' and a.op=='BuyBox' and not a.ok then local w=R.instance;if w and w._bankAsk then M.Back(w) end end
   return result(a)
  end
 end
end
PRPGE_BankBoxAgain=M
return M
