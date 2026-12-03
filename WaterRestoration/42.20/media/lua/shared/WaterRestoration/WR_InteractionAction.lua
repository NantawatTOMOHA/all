require "TimedActions/ISBaseTimedAction"
require "WaterRestoration/WR_Power"
require "WaterRestoration/WR_Requirements"
require "WaterRestoration/WR_Regions"

WR_InteractionAction=ISBaseTimedAction:derive("WR_InteractionAction")
function WR.actionState()
    if isClient() then return WR.ClientState or {} end
    return WR.Server and WR.Server.getData() or {}
end
function WR.interactionDuration(command,target)
    local duration=({repairCentral=600,repairPanel=450,repairStation=450,activateWater=300,resyncWater=300,activateStation=350,maintainStation=350,turnValve=361})[command]
    if command=="maintain" then duration=target and target.kind=="valve" and 361 or (target and target.id=="central" and 400 or 350) end
    return WR.actionTime(command,target,duration or 300)
end

function WR_InteractionAction:isValid()
    if not self.character or not self.target then return false end
    local state=WR.actionState()
    if ((state.revisions or {})[self.target.id] or 0)~=self.expectedRevision then return false end
    if WR.Power.block(self.command,self.target,state) then return false end
    local toolType=WR.interactionTool(self.target,self.command)
    if toolType then
        local hand=self.character:getPrimaryHandItem()
        if not hand or hand:getType()~=toolType or not self.character:getInventory():containsTypeRecurse(toolType) then return false end
    end
    if not WR.canMaterials(self.character,self.target,self.command) then return false end
    if WR.isValveRepair(self.target,self.command) and WR.option("RequireWeldingMask") then
        local _,mask=WR.weldingTools(self.character)
        if not mask or self.character:getWornItem(mask:getBodyLocation())~=mask then return false end
    end
    local square = getCell():getGridSquare(self.target.x, self.target.y, self.target.z)
    if not square then return false end
    local dx = self.character:getX() - self.target.x
    local dy = self.character:getY() - self.target.y
    return self.character:getZ() == self.target.z and (dx * dx + dy * dy) <= 9
end

function WR_InteractionAction:waitToStart()
    self.character:faceLocation(self.target.x, self.target.y)
    return self.character:shouldBeTurning()
end

function WR_InteractionAction:start()
    self:setActionAnim(WR.isValveRepair(self.target,self.command) and "BlowTorch" or "Loot")
    if WR.interactionTool(self.target,self.command) then self:setOverrideHandModels(self.character:getPrimaryHandItem(),nil) end
    self.character:reportEvent("EventLootItem")
    local sound = self.target.kind == "valve" and "WR_ValveTurn" or "WR_Computer"
    if self.command == "repairCentral" or self.command == "repairPanel" or self.command == "repairStation" then sound = "WR_ComputerRepair" end
    if (self.command == "maintain" or self.command == "maintainStation") and self.target.kind ~= "valve" then sound = "WR_ComputerRepair" end
    if self.command == "maintain" and self.target.kind == "valve" then sound = "BlowTorch" end
    if self.command == "activateWater" then sound = "GeneratorStarting" end
    if self.command == "activateStation" then sound=nil end
    local preferences = self.character:getModData().WRConsolePreferences
    local preferenceKey=self.target.kind=="distributor" and ("region_"..self.target.id) or self.target.id
    local terminal = preferences and preferences[preferenceKey]
    if sound and (self.target.kind == "valve" or not terminal or terminal.audio ~= false) then
        self.sound = WR.playSound(self.character, sound)
    end
end

function WR_InteractionAction:update()
    self.character:faceLocation(self.target.x, self.target.y)
end

function WR_InteractionAction:stop()
    if self.sound then self.character:stopOrTriggerSound(self.sound) end
    ISBaseTimedAction.stop(self)
end

-- B42 calls complete on the server (or locally in singleplayer).
function WR_InteractionAction:complete()
    if isClient() or not self:isValid() then return false end
    if self.applied then return true end
    self.applied=true
    if not WR.Server or not WR.Server.handleCommand then return false end
    WR.Server.handleCommand(self.command,self.character,{target=self.target.id,x=self.target.x,y=self.target.y,z=self.target.z,expectedRevision=self.expectedRevision})
    return true
end
function WR_InteractionAction:perform()
    if self.sound then self.character:stopOrTriggerSound(self.sound) end
    ISBaseTimedAction.perform(self)
end
function WR_InteractionAction:getDuration()
    return WR.interactionDuration(self.command,self.target)
end
-- Parameter names must match instance fields: NetTimedAction serializes them.
function WR_InteractionAction:new(character,target,command,expectedRevision)
    local o=ISBaseTimedAction.new(self,character)
    o.target=target;o.command=command;o.expectedRevision=expectedRevision or 0
    o.maxTime=o:getDuration()
    return o
end
