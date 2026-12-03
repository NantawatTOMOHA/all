require "TimedActions/ISBaseTimedAction"
require "WaterRestoration/WR_Laptop"
WRLaptopAction=ISBaseTimedAction:derive("WRLaptopAction")
local L=WR.Laptop
function WRLaptopAction:isValid()
    return self.character~=nil and L.find(self.character,self.itemId,self.x,self.y,self.z)~=nil
end
function WRLaptopAction:start()
    self:setActionAnim("Loot");self.character:reportEvent("EventLootItem")
end
function WRLaptopAction:complete()
    if isClient() or not self:isValid() then return false end
    if self.applied then return true end
    if not L.handle then return false end
    self.applied=true
    L.handle(self.command,self.character,{id=self.itemId,x=self.x,y=self.y,z=self.z,expectedRevision=self.expectedRevision,show=self.command=="open"})
    return true
end
function WRLaptopAction:perform() ISBaseTimedAction.perform(self) end
function WRLaptopAction:getDuration() return self.command=="batteries" and 120 or 35 end
function WRLaptopAction:new(character,itemId,command,x,y,z,expectedRevision)
    local o=ISBaseTimedAction.new(self,character)
    o.itemId=itemId;o.command=command;o.x=x;o.y=y;o.z=z;o.expectedRevision=expectedRevision or 0
    o.maxTime=o:getDuration();return o
end
