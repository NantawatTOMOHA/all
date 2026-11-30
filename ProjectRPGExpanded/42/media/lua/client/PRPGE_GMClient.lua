-- Survivor PDA: the admin panel's heal, done on the survivor's own game when the server asks (multiplayer).
-- Only the server sends it (an admin asked it, checked there).
-- 1.0.12: money from the server, shown over the survivor's head ('+$1,000 - from the server')
local function T(k,fb) local ok,s=pcall(getText,'UI_PRPGE_'..k);if ok and type(s)=='string' and s~='UI_PRPGE_'..k then return s end;return fb end
local function money(n) local s=tostring(math.floor(n));local out=''
 while #s>3 do out=','..s:sub(-3)..out;s=s:sub(1,-4) end;return '$'..s..out end
function PRPGE_GMMoneyNote(n,how)
 local p=getSpecificPlayer and getSpecificPlayer(0);n=math.floor(tonumber(n) or 0);if not p or n<1 then return end
 local s='+'..money(n)..' - '..(how=='cash' and T('AdminMoneyGotCash','from the server (cash)') or T('AdminMoneyGotBank','from the server, into your bank account'))
 if HaloTextHelper then if not pcall(function() HaloTextHelper.addGoodText(p,s) end) then pcall(function() HaloTextHelper.addText(p,s) end) end end
 pcall(function() getSoundManager():playUISound('PRPGE_PDA_BankCoin') end)
end
if Events and Events.OnServerCommand then Events.OnServerCommand.Add(function(module,command,args)
 if module=='PRPGEAdmin' and command=='Money' and type(args)=='table' then PRPGE_GMMoneyNote(args.n,args.how);return end
 if module~='PRPGEAdmin' or command~='Heal' then return end
 local p=getSpecificPlayer and getSpecificPlayer(0);local bd=p and p.getBodyDamage and p:getBodyDamage()
 if bd then pcall(function() bd:RestoreToFullHealth() end) end
end) end
return true
