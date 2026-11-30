-- Resident traders (shared): a visiting trader (Features/Traders) can be asked to stay and live at the base, as its trader.
-- In A-Life's conversation: "Would you stay with us?" (JIMMY_TRADER_STAY) to the trader of a party waiting outside your base;
-- to a resident trader "Sell what we can spare." / "Stop selling our stores." (JIMMY_TRADER_SURPLUS_ON / _OFF). The server
-- side (server/.../Residents/TraderShop.lua) answers, checks the conditions (TS.refusal, pure: tested), makes them a resident
-- (Residents' recruit, alone and with jimmyResident.trader) and keeps their shop (Services/TraderStock). Residents' layout
-- puts them at the stall in their Guard and Free shifts (R.tradesNow). Option Traders_CanStay (on); off, nobody is asked
-- and a resident trader is an ordinary resident (R.traderOf answers nil), their shop kept for when it's on again.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Residents/Residents"
local J = ProjectALifeJimmy
local R = J.Residents

local TS = J.TraderStay or {}
J.TraderStay = TS

-- (text is set from Translate/EN when the choice is added; words are what A-Life's classifier matches in typed chat)
TS.stay = { id = "JIMMY_TRADER_STAY", text = "Would you stay with us?", words = "stay with us", topic = "Personal" }
TS.surplusOn = { id = "JIMMY_TRADER_SURPLUS_ON", text = "Sell what we can spare.", words = "sell our surplus", topic = "Supplies" }
TS.surplusOff = { id = "JIMMY_TRADER_SURPLUS_OFF", text = "Stop selling our stores.", words = "stop selling", topic = "Supplies" }

-- Standing labels from worst to best (the faction they came from must be friendly or better).
TS.rank = { hostile = 0, careful = 1, neutral = 2, friendly = 3, allied = 4 }

local function opt(name, default) return J.opt("Traders_" .. name, default) end
function TS.minOpinion() return tonumber(opt("StayOpinion", 16)) or 16 end
function TS.cost() return math.max(0, math.floor(tonumber(opt("StayCost", 10)) or 10)) end
TS.minTrades = 1   -- with A-Life's opinion off: a trade with them first

-- A visiting trader's info on this machine (memory.jimmyTrader, or the old relay copy, J.relayCopy, on a record not cleaned yet).
function TS.visitInfo(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if memory == nil then return nil end
    if type(memory.jimmyTrader) == "table" then return memory.jimmyTrader end
    local relay = J.relayCopy(memory) or {}
    return type(relay.jimmyTrader) == "table" and relay.jimmyTrader or nil
end

-- A resident trader's role on this machine (their jimmyResident, or the old relay copy, J.relayCopy, on a record not cleaned yet).
function TS.residentTrader(record)
    local trader = R.traderOf(record)
    if trader ~= nil then return trader end
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    local relay = memory and J.relayCopy(memory) or nil
    local res = relay and type(relay.jimmyResident) == "table" and relay.jimmyResident or nil
    if res == nil or type(res.trader) ~= "table" or not J.enabled("resident_traders") then return nil end
    return res.trader
end

-- "Would you stay with us?" is offered (A-Life's choice.show; the server answers too): to the
-- trader of one of our parties waiting at a base (not a guard, not A-Life's door visitor). No record here yet: offered.
function TS.showStay(view)
    if not J.enabled("resident_traders") then return false end
    if type(view) ~= "table" or type(view.record) ~= "table" then return true end
    local info = TS.visitInfo(view.record)
    return type(info) == "table" and info.role == "trader" and J.TraderGoods.isTrader(info.kind) and info.alife ~= true and info.phase == "waiting"
end

function TS.showSurplus(on)
    return function(view)
        if type(view) ~= "table" or type(view.record) ~= "table" then return false end
        local trader = TS.residentTrader(view.record)
        if trader == nil then return false end
        return (trader.surplus == true) ~= on
    end
end

-- Why they won't stay, or nil: they will. Pure (the server fills in the facts):
--   f = { on, residents (Residents on), info (their jimmyTrader), manages (the asker runs the visit's base), label (the asker's
--         standing with their faction), opinionOn (A-Life 1.4's per-person opinion is there and on), opinion, minOpinion,
--         trades (the asker's trades with this party), minTrades, capacity (beds; nil: not counted), headcount, supplies, cost }
-- The order is the order a player would fix them in: who they are, whose base, how they feel, then the base's beds and stores.
function TS.refusal(f)
    if type(f) ~= "table" or f.on ~= true or f.residents ~= true then return "off" end
    local info = f.info
    if type(info) ~= "table" or info.role ~= "trader" or not J.TraderGoods.isTrader(info.kind) then return "not_trader" end
    if info.alife == true or info.phase ~= "waiting" then return "not_waiting" end
    if f.manages ~= true then return "not_yours" end
    if (TS.rank[tostring(f.label)] or 0) < TS.rank.friendly then return "standing" end
    if f.opinionOn == true then
        if (tonumber(f.opinion) or -math.huge) < (tonumber(f.minOpinion) or 0) then return "opinion" end
    elseif (tonumber(f.trades) or 0) < (tonumber(f.minTrades) or TS.minTrades) then
        return "no_trade"
    end
    if f.capacity == nil then return "beds_unknown" end
    if (tonumber(f.capacity) or 0) - (tonumber(f.headcount) or 0) < 1 then
        return f.uncounted == true and "beds_unknown" or "no_bed"   -- (no room in what was counted, with quarters not counted yet)
    end
    if (tonumber(f.supplies) or 0) < (tonumber(f.cost) or 0) then return "supplies" end
    return nil
end

-- What they say to a refusal (a line group: IGUI_ALJ_TraderStay_No<group>_1..n) and the notice that tells the player why.
TS.lineGroup = { off = "Busy", not_trader = "Busy", not_waiting = "Busy", not_yours = "NotYours", standing = "Trust",
    opinion = "Trust", no_trade = "Trade", beds_unknown = "Room", no_bed = "Room", supplies = "Room" }
TS.whys = { "off", "not_trader", "not_waiting", "not_yours", "standing", "opinion", "no_trade", "beds_unknown", "no_bed", "supplies" }
function TS.whyKey(why) return "IGUI_ALJ_TraderStay_Why_" .. tostring(why) end

J.feature{
    id = "resident_traders", option = "Traders_CanStay", default = true,
    diag = function(delta, side)
        local m = TS.server
        if side ~= "world" or m == nil then return nil end
        return { traders_stayed = delta("traders_stayed", m.stayed), shop_restocks = delta("shop_restocks", m.restocked),
            shop_bought = delta("shop_bought", m.bought) }
    end,
    status = function(ctx)
        if type(TS.status) ~= "function" then return nil end
        return TS.status(ctx)
    end,
}

J.addInstaller("resident_traders_choice", function()
    if not J.enabled("resident_traders") then return end
    TS.stay.text = J.t("IGUI_ALJ_TraderStay_Choice")
    TS.stay.tip = J.t("IGUI_ALJ_TraderStay_ChoiceTip")
    TS.stay.show = TS.showStay
    TS.surplusOn.text = J.t("IGUI_ALJ_TraderStay_SurplusOn")
    TS.surplusOn.show = TS.showSurplus(true)
    TS.surplusOff.text = J.t("IGUI_ALJ_TraderStay_SurplusOff")
    TS.surplusOff.show = TS.showSurplus(false)
    if not J.addTalkChoice("resident_traders", TS.stay) then return end
    J.addTalkChoice("resident_traders", TS.surplusOn)
    J.addTalkChoice("resident_traders", TS.surplusOff)
end)

return TS
