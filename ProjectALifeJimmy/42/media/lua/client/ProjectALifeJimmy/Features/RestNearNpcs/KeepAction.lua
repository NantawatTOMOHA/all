-- Resting near NPCs: the invisible "stay calm" timed action (ISALJStayCalm). The game drops fast-forward for any
-- "zombie" near you every frame, and the only Lua it runs between that drop and counting the frame's time is the
-- current timed action's isValid (Client.lua C.tick puts the speed back there). When you're doing nothing there is no
-- such action, so while you want fast-forward with a harmless NPC near, this one runs: no animation, no progress bar,
-- no end of its own. It makes way at once for anything you queue (it completes; it never stops, which would clear your
-- queue), ends when you walk, run, aim or press a key (Client.lua C.onKey), and a few seconds after it's no longer needed.
-- Single player only (Client.lua adds it; an MP client has no speed controls), and with no `complete` method it would be
-- a client-only action anyway.

require "TimedActions/ISBaseTimedAction"
require "TimedActions/ISTimedActionQueue"
require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/RestNearNpcs/RestNearNpcs"
local J = ProjectALifeJimmy
local R = J.RestNearNpcs

ISALJStayCalm = ISBaseTimedAction:derive("ISALJStayCalm")

function ISALJStayCalm:isValid()
    local C = R.client
    if C ~= nil then pcall(C.tick, self.character) end
    return true
end

function ISALJStayCalm:update()
    local C = R.client
    local queue = ISTimedActionQueue.getTimedActionQueue(self.character)
    local behind = type(queue) == "table" and type(queue.queue) == "table" and #queue.queue > 1
    local idle = C == nil or C.want == nil or not R.on() or J.nowMs() - (C.neededAt[self.character] or 0) > C.quitMs
    -- (asleep: the game's sleep runs its own speed and refuses actions, so ours is never kept through one)
    local asleep = C ~= nil and type(C.asleep) == "function" and C.asleep(self.character)
    if behind or idle or asleep then self:forceComplete() end
end

-- (no start: only setActionAnim marks the character as performing an action, and a seated player must stay seated)

-- Ours ending isn't an action of the player's ending. The interact key notes the running action to start again after a
-- door or a window: never ours. And the game puts the speed back to normal when the last action ends (the "reset game
-- speed" option): not for ours, or fast-forward would stop each time an NPC walks off.
local function leaveNoTrace(self)
    local _, again = J.call(self.character, "getTimedActionToRetrigger")
    if again ~= nil and again == self.action then J.call(self.character, "setTimedActionToRetrigger", nil) end
end

local function keepSpeed(self)
    local queue = ISTimedActionQueue.getTimedActionQueue(self.character)
    if type(queue) == "table" and type(queue.queue) == "table" and #queue.queue == 0 then
        ISTimedActionQueue.shouldResetGameSpeed = false
    end
end

function ISALJStayCalm:stop()
    leaveNoTrace(self)
    ISBaseTimedAction.stop(self)
    keepSpeed(self)
end

local function alwaysStart() return true end

-- An action queued behind ours starts as it would have from the empty queue the player saw: the game asks no
-- isValidStart of the first action in a queue (ISTimedActionQueue:addToQueue), only of the next one when an action
-- completes (onCompleted), where a "no" drops it as a bugged action (a cigarette or a drink on a full stomach).
function ISALJStayCalm:perform()
    leaveNoTrace(self)
    local queue = ISTimedActionQueue.getTimedActionQueue(self.character)
    local list = type(queue) == "table" and queue.queue or nil
    local behind = type(list) == "table" and list[1] == self and list[2] or nil
    if type(behind) ~= "table" then behind = nil end
    if behind ~= nil then behind.isValidStart = alwaysStart end
    ISBaseTimedAction.perform(self)
    if behind ~= nil then behind.isValidStart = nil end   -- (its class's own answer again)
    keepSpeed(self)
end

function ISALJStayCalm:new(character)
    local o = ISBaseTimedAction.new(self, character)
    o.maxTime = -1
    o.useProgressBar = false
    o.stopOnWalk, o.stopOnRun, o.stopOnAim = true, true, true
    o.retriggerLastAction = true          -- (starting doesn't clear an action the game means to start again)
    o.allowedWhileDraggingCorpses = true
    o.jimmyCalm = true                    -- (Client.lua C.hook leaves it alone: its own isValid already ticks)
    return o
end

return ISALJStayCalm
