require "ProjectALife/Core/ALifeText"
require "ProjectALife/Talk/ALifeTalk5Home"
require "ProjectALife/UI2/ALifeUI2Talk"
require "ProjectALife/UI2/ALifeUI2TalkPool"

ProjectALife = ProjectALife or {}

local C = { metrics = { shown = 0, expired = 0 } }
ProjectALife.UI2Talk5 = C

local T5 = ProjectALife.Talk5Home
local Pool = ProjectALife.UI2TalkPool
local Talk2 = ProjectALife.UI2Talk
local W = Talk2 ~= nil and Talk2.Window or nil
if W == nil or Pool == nil then return C end

function C.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function C.line(win)
    local mark = win.t5Mark
    if mark == nil then return nil end
    if C.now() - mark.at > T5.numbers.ackMs then
        win.t5Mark, win.ftLines = nil, nil
        C.metrics.expired = C.metrics.expired + 1
        return nil
    end
    return Talk2.text(mark.status == "added" and T5.ui.added.text or T5.ui.updated.text)
end

local previousExtras = W.takeExtras
function W:takeExtras(args)
    local note = type(args) == "table" and args.t5 or nil
    if type(note) == "table" and T5.on("talk5_ack") and (note.contact == "added" or note.contact == "updated") then
        self.t5Mark, self.ftLines = { status = note.contact, at = C.now() }, nil
        C.metrics.shown = C.metrics.shown + 1
    end
    return previousExtras(self, args)
end

local previousLines = Pool.lines
function Pool.lines(win)
    local lines = previousLines(win)
    local text = C.line(win)
    if text ~= nil then table.insert(lines, 1, text) end
    return lines
end

local previousImpact = Pool.drawImpact
function Pool.drawImpact(win)
    if win.t5Mark ~= nil then C.line(win) end
    return previousImpact(win)
end

return C
