require "WaterRestoration/WR_InteractionAction"
require "WaterRestoration/WR_Power"
local P=WR.Power
WRGeneratorAction=ISBaseTimedAction:derive("WRGeneratorAction")
WR.GeneratorAction=WRGeneratorAction
local A=WRGeneratorAction
function A:isValid()
 if not P.near(self.character,self.target) then return false end
 return (((WR.actionState().revisions or {}).generator or 0)==self.expectedRevision)
end
function A:start()
 self:setActionAnim(self.command=="fuelGenerator" and "refuelgascan" or "Loot")
 if self.item then self:setOverrideHandModels(self.item,nil) end
 self.character:faceLocation(self.target.x,self.target.y)
 self.sound=WR.playSound(self.character, self.command=="fuelGenerator" and "GeneratorAddFuel" or (self.command=="startGenerator" and "GeneratorStarting" or "WR_ComputerRepair"))
end
function A:update() self.character:faceLocation(self.target.x,self.target.y) end
function A:stop() if self.sound then self.character:stopOrTriggerSound(self.sound) end;ISBaseTimedAction.stop(self) end
function A:complete()
 if isClient() or not self:isValid() then return false end
 if self.applied then return true end
 if not WR.Server or not WR.Server.handleCommand then return false end
 self.applied=true
 WR.Server.handleCommand(self.command,self.character,{target="generator",x=self.target.x,y=self.target.y,z=self.target.z,expectedRevision=self.expectedRevision,itemId=self.item and self.item:getID()})
 return true
end
function A:perform()
 if self.sound then self.character:stopOrTriggerSound(self.sound) end
 ISBaseTimedAction.perform(self)
end
function A:getDuration()
 return WR.actionTime(self.command,self.target,(self.command=="repairGenerator" or self.command=="serviceGenerator") and 450 or 100)
end
function A:new(character,target,command,item,expectedRevision)
 local o=ISBaseTimedAction.new(self,character);o.target=target;o.command=command;o.item=item
 o.expectedRevision=expectedRevision or 0;o.maxTime=o:getDuration();return o
end
