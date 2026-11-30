-- Refugees (shared): how a waiting refugee party is answered in conversation and from the right-click menu. The two talk
-- choices, "You can stay with us." and "Sorry, we can't take anyone.", show only for a refugee party waiting at a base; the
-- right-click "Take them in" / "Send them away" (HandGifts/GiftWindow.lua) shows to the people who run that base. The answer
-- is decided on the server (server/.../Residents/RefugeeJoin.lua, command refugeeAnswer).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
local J = ProjectALifeJimmy

local RY = J.RefugeeStay or {}
J.RefugeeStay = RY

-- (text is set from Translate/EN when the choices are added; words are what A-Life's classifier matches in typed chat)
RY.yes = { id = "JIMMY_REFUGEE_YES", words = "you can stay", topic = "Personal" }
RY.no = { id = "JIMMY_REFUGEE_NO", words = "cant take anyone", topic = "Personal" }

-- A refugee party's info on this machine (memory.jimmyTrader, or the relayed copy): nil for anyone else.
function RY.info(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if memory == nil then return nil end
    if type(memory.jimmyTrader) == "table" then return memory.jimmyTrader end
    local relay = J.relayCopy(memory) or {}
    return type(relay.jimmyTrader) == "table" and relay.jimmyTrader or nil
end

-- The info of a refugee who is waiting to be let in (not yet answered, not walking off), or nil.
function RY.waiting(record)
    local info = RY.info(record)
    if type(info) ~= "table" or info.kind ~= "refugees" or info.phase ~= "waiting" or info.alife == true then return nil end
    return info
end

-- The talk choices are offered (A-Life's choice.show) for a refugee party waiting at a base. No record here: offered.
function RY.show(view)
    if not J.enabled("refugee_join") then return false end
    if type(view) ~= "table" or type(view.record) ~= "table" then return true end
    return RY.waiting(view.record) ~= nil
end
RY.yes.show, RY.no.show = RY.show, RY.show

-- The right-click "Take them in" / "Send them away" for this player: a waiting refugee party at a base they run. (The menu
-- only: the server checks the same again.)
function RY.askingHere(record, player)
    local info = RY.waiting(record)
    local B = J.BaseAreas
    if info == nil or B == nil or type(player) ~= "table" then return false end
    local base = B.base(info.baseId)
    if base == nil then return false end
    local who = B.who(player)
    return B.canManage(base, who.key, who.faction, who.admin) == true
end

J.feature{ id = "refugee_join", option = "Refugees_Enabled" }

J.addInstaller("refugee_join_choices", function()
    if not J.enabled("refugee_join") then return end
    RY.yes.text = J.t("IGUI_ALJ_Refugees_ChoiceYes")
    RY.no.text = J.t("IGUI_ALJ_Refugees_ChoiceNo")
    if not J.addTalkChoice("refugee_join", RY.yes) then return end
    J.addTalkChoice("refugee_join", RY.no)
end)

-- The same two answers at a door (A-Life's door talk, offered by the server's choices wrap in VisitsDoor.lua for our
-- refugee visit only). No show: A-Life offers a door choice only where its list has it.
RY.doorYes = { id = "JIMMY_DOOR_JOIN", words = "you can stay", topic = "Personal", door = true }
RY.doorNo = { id = "JIMMY_DOOR_TURN_AWAY", words = "cant take anyone", topic = "Personal", door = true }
J.addInstaller("refugee_door_choices", function()
    if not J.enabled("refugee_join") then return end
    RY.doorYes.text = J.t("IGUI_ALJ_Refugees_ChoiceYes")
    RY.doorNo.text = J.t("IGUI_ALJ_Refugees_ChoiceNo")
    J.addTalkChoice("refugee_door_choices", RY.doorYes)
    J.addTalkChoice("refugee_door_choices", RY.doorNo)
end)

return RY
