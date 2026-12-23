require "TimedActions/ISBaseTimedAction"
require "WolfBondWellnessCore/WBWellnessCore"
local W=WolfBondWellnessCore
local function getPlayerSafe(n) return (getSpecificPlayer and getSpecificPlayer(n or 0)) or (getPlayer and getPlayer()) or nil end
local function doAction(c, fn) if fn then fn(c) end end
local function onContext(playerNum, context, worldObjects, test)
    if test or not context then return end
    if not (WolfBondWellnessCore and WolfBondWellnessCore.Config and WolfBondWellnessCore.Config.WorldContextEnabled == true) then return end -- p5c hidden from normal world context
    local p=getPlayerSafe(playerNum)
    local root=context:addOption("Wellness", nil, nil)
    local sub=ISContextMenu:getNew(context); context:addSubMenu(root, sub)
    sub:addOption("Stretch", p, function(c) doAction(c, W.StretchRoutine) end)
    sub:addOption("Breathing Meditation", p, function(c) doAction(c, W.BreathingMeditation) end)
    sub:addOption("Yoga", p, function(c) doAction(c, W.YogaRoutine) end)
end
if Events and Events.OnFillWorldObjectContextMenu then Events.OnFillWorldObjectContextMenu.Add(onContext) end
