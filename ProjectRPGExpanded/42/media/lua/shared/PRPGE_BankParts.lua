-- Survivor PDA 1.0.12 (Workshop report: "a feature to turn off only the stock market? ... way less requests"; user: every
-- part of the mod can be switched off so it is gone for those who do not want it): one world switch for every part of
-- the SURVIVOR.NET BANK. A part switched off leaves every PDA (its bank tab, its tiles, its casino card, its forge tab),
-- its server work stops (the stock market no longer moves - it resumes from that moment when switched on again - and
-- its prices leave the bank sync; the jackpot broadcast and the wheel mail stop with the casino) and its commands are
-- refused. What is already running can still be finished: a blackjack hand, a wheel prize waiting, leaving a roulette
-- room (chips back). Stored data (shares, open orders, accounts) is kept for when the part comes back.
local P={KEYS={market='BankMarketEnabled',shop='BankBoxShopEnabled',casino='BankCasinoEnabled',slots='BankSlotsEnabled',wheel='BankWheelEnabled',
 bj='BankBlackjackEnabled',pachi='BankPachinkoEnabled',roulette='BankRouletteEnabled',forge='BankForgeEnabled',mend='BankSoulMendEnabled',xfer='BankTransferEnabled',pawn='BankPawnEnabled',poker='BankPokerEnabled',dice='BankDiceEnabled'}}   -- 1.0.12: + the PAWN, POKER NIGHT
-- a part inside another one is off with it
P.NEEDS={slots='casino',wheel='casino',bj='casino',pachi='casino',roulette='casino',poker='casino',dice='casino',mend='forge'}
-- the bank commands each part owns (refused while it is off; the forge and the transfers keep their own older checks)
P.CMD={Buy='market',Sell='market',Limit='market',Cancel='market',Orders='market',BuyBox='shop',Spin='slots',Wheel='wheel',WheelSkip='wheel',WheelMail='wheel',
 BJDeal='bj',Pachi='pachi',SoulMend='mend',Pawn='pawn',MkList='pawn',MkBuy='pawn',MkOffer='pawn'}
-- the bank tabs and the casino games of each part
P.VIEW={market='market',boxes='shop',casino='casino',forge='forge',transfer='xfer',pawn='pawn'}
P.GAME={slots='slots',wheel='wheel',bj='bj',pachinko='pachi',roulette='roulette',poker='poker',dice='dice'}
function P.On(id)
 local k=P.KEYS[id];if not k then return true end
 local ok,v=pcall(function() return require('PRPGE_Settings').Get(k) end)
 if ok and v==false then return false end
 local n=P.NEEDS[id];if n then return P.On(n) end
 return true
end
function P.All() local o={};for id in pairs(P.KEYS) do o[id]=P.On(id) end;return o end
PRPGE_BankParts=P
return P
