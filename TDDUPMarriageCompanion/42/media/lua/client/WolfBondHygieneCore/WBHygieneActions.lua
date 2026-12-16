require "TimedActions/ISBaseTimedAction"
require "WolfBondHygieneCore/WBHygieneCore"

ISWolfBond_WashHands = ISBaseTimedAction:derive("ISWolfBond_WashHands")
function ISWolfBond_WashHands:new(character, withSoap) local o=ISBaseTimedAction.new(self, character); o.character=character; o.withSoap=withSoap; o.maxTime=80; o.stopOnWalk=true; o.stopOnRun=true; return o end
function ISWolfBond_WashHands:isValid() return self.character ~= nil end
function ISWolfBond_WashHands:perform() WolfBondHygieneCore.WashHands(self.character, self.withSoap); ISBaseTimedAction.perform(self) end

ISWolfBond_BrushTeeth = ISBaseTimedAction:derive("ISWolfBond_BrushTeeth")
function ISWolfBond_BrushTeeth:new(character) local o=ISBaseTimedAction.new(self, character); o.character=character; o.maxTime=100; o.stopOnWalk=true; o.stopOnRun=true; return o end
function ISWolfBond_BrushTeeth:isValid() return self.character ~= nil end
function ISWolfBond_BrushTeeth:perform() WolfBondHygieneCore.BrushTeeth(self.character); ISBaseTimedAction.perform(self) end

local function getPlayerSafe(n) return (getSpecificPlayer and getSpecificPlayer(n or 0)) or (getPlayer and getPlayer()) or nil end
local function onContext(playerNum, context, worldObjects, test)
    if test or not context then return end
    if not (WolfBondHygieneCore and WolfBondHygieneCore.Config and WolfBondHygieneCore.Config.WorldContextEnabled == true) then return end -- p5c hidden from normal world context
    local p=getPlayerSafe(playerNum)
    local root=context:addOption("Hygiene", nil, nil)
    local sub=ISContextMenu:getNew(context); context:addSubMenu(root, sub)
    sub:addOption("Wash Hands", p, function(c) ISTimedActionQueue.add(ISWolfBond_WashHands:new(c, false)) end)
    sub:addOption("Wash Hands With Soap", p, function(c) ISTimedActionQueue.add(ISWolfBond_WashHands:new(c, true)) end)
    sub:addOption("Brush Teeth", p, function(c) ISTimedActionQueue.add(ISWolfBond_BrushTeeth:new(c)) end)
end
if Events and Events.OnFillWorldObjectContextMenu then Events.OnFillWorldObjectContextMenu.Add(onContext) end
