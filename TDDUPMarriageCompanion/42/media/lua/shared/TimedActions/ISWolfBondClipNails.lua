require "TimedActions/ISBaseTimedAction"
require "WolfBondNails/WBNails_Core"

ISWolfBondClipNails = ISBaseTimedAction:derive("ISWolfBondClipNails")

function ISWolfBondClipNails:isValid()
    if not self.character or not self.tool then return false end
    if self.tool.isBroken and self.tool:isBroken() then return false end
    return WolfBondNails.isGroomingTool(self.tool)
end

function ISWolfBondClipNails:update()
    if self.tool then
        self.tool:setJobDelta(self:getJobDelta())
    end
end

function ISWolfBondClipNails:start()
    if self.tool then
        self.tool:setJobType(self.jobText)
        self.tool:setJobDelta(0.0)
    end

    -- B42-safe: no forced sit/lie state and no custom animation ownership.
    if self.toolKind == "scissors" then
        self.sound = self.character:playSound("HairCutScissors")
    else
        self.sound = self.character:playSound("HairCutScissors")
    end
end

function ISWolfBondClipNails:stopSound()
    if self.sound and self.character and self.character:getEmitter():isPlaying(self.sound) then
        self.character:stopOrTriggerSound(self.sound)
    end
end

function ISWolfBondClipNails:stop()
    self:stopSound()
    if self.tool then
        self.tool:setJobDelta(0.0)
    end
    ISBaseTimedAction.stop(self)
end

function ISWolfBondClipNails:perform()
    self:stopSound()
    if self.tool then
        self.tool:setJobDelta(0.0)
    end
    ISBaseTimedAction.perform(self)
end

function ISWolfBondClipNails:complete()
    WolfBondNails.trim(self.character, self.target, self.tool)
    return true
end

function ISWolfBondClipNails:getDuration()
    if self.character:isTimedActionInstant() then return 1 end
    return self.maxTime
end

function ISWolfBondClipNails:new(character, tool, target)
    local o = ISBaseTimedAction.new(self, character)
    o.tool = tool
    o.target = target or "finger"
    o.toolKind = WolfBondNails.getToolKind(tool)

    local baseTime = 160
    if o.toolKind == "scissors" then baseTime = 260 end
    if o.target == "toe" then baseTime = baseTime + 60 end

    o.maxTime = baseTime
    o.jobText = o.target == "toe" and getText("ContextMenu_WBNails_ClipToenails") or getText("ContextMenu_WBNails_ClipFingernails")
    o.stopOnWalk = true
    o.stopOnRun = true
    o.stopOnAim = true
    return o
end
