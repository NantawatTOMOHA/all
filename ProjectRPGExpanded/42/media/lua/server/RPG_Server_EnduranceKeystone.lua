-- Multiplayer chance service for native, client-owned endurance.
-- Requests carry a bounded before/after sample; the server checks the owning
-- player's purchased node, derives the remaining cost and rolls its own RNG.
local K=require 'RPG_Shared_EnduranceKeystone'
local Calc=require 'RPG_Server_Calculate'
local Service={}
local ledgers=setmetatable({}, {__mode='k'})
local function now()
    if getTimestampMs then return getTimestampMs()/1000 end
    if getTimeInMillis then return getTimeInMillis()/1000 end
    return 0
end
local function reply(player,args,refund)
    if sendServerCommand then
        sendServerCommand(player,K.MODULE,'EnduranceResult',{
            sequence=args.sequence,session=args.session,refund=refund or 0,won=(refund or 0)>0})
    end
end
function Service.attempt(player,args)
    if isClient and isClient() and not (isServer and isServer()) then return false end
    if not (isServer and isServer()) and not (isMultiplayer and isMultiplayer()) then return false end
    if not player or type(args)~='table' then return false end
    if not K.finite(args.sequence) or args.sequence<1 or args.sequence%1~=0
        or args.sequence>9000000000000 or type(args.session)~='string'
        or #args.session<1 or #args.session>64 or not args.session:match('^[%w_%.%-]+$') then return false end
    if not K.finite(args.before) or not K.finite(args.after)
        or args.before<0 or args.before>1 or args.after<0 or args.after>=args.before then
        reply(player,args,0);return false
    end
    local md=player.getModData and player:getModData()
    local st=md and md.RPGSkillTree
    if not st or not K.active(st.nodes) or not st.nodes[K.PARENT]
        or (player.isDead and player:isDead()) then reply(player,args,0);return false end
    local time=now()
    local ledger=ledgers[player]
    if not ledger then ledger={tokens=4,time=time,seen={},order={}};ledgers[player]=ledger end
    ledger.tokens=math.min(4,ledger.tokens+math.max(0,time-ledger.time)*8)
    ledger.time=time
    local key=args.session..':'..tostring(args.sequence)
    if ledger.seen[key]~=nil then reply(player,args,ledger.seen[key]);return false end
    ledger.seen[key]=0;ledger.order[#ledger.order+1]=key
    if #ledger.order>64 then ledger.seen[table.remove(ledger.order,1)]=nil end
    if ledger.tokens<1 then reply(player,args,0);return false end
    ledger.tokens=ledger.tokens-1
    local factors=Calc.CalculateAndStoreFactors(player) or st.factors or {}
    local _,cost=K.drain(args.before,args.after,factors.staminaDrain)
    local refund=cost>0 and K.roll(st.nodes) and cost or 0
    ledger.seen[key]=refund -- replay the same result without another random roll
    reply(player,args,refund)
    return true
end
Events.OnClientCommand.Add(function(module,command,player,args)
    if module==K.MODULE and command=='EnduranceAttempt' then Service.attempt(player,args) end
end)
if Events.OnPlayerDeath then Events.OnPlayerDeath.Add(function(player) ledgers[player]=nil end) end
return Service
