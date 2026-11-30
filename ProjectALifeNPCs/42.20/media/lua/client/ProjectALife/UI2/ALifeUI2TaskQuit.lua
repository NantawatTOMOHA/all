require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/UI2/ALifeUI2Missions"

ProjectALife = ProjectALife or {}

local Q = { armed = nil, armMs = 3000, metrics = { armed = 0, sent = 0 } }
ProjectALife.UI2TaskQuit = Q

function Q.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("dlgtrees_tasks") == true
end

function Q.now() return type(getTimestampMs) == "function" and getTimestampMs() or 0 end

function Q.send(id)
    local player = getSpecificPlayer(0)
    if player == nil then return false end
    Q.metrics.sent = Q.metrics.sent + 1
    if type(isClient) == "function" and isClient() then
        sendClientCommand(player, "ProjectALife", "taskAbandon", { id = id })
    elseif ProjectALife.TaskGiverWatch ~= nil then
        ProjectALife.TaskGiverWatch.onClientCommand("ProjectALife", "taskAbandon", player, { id = id })
    end
    local missions = ProjectALife.UI2Missions
    if missions ~= nil and type(missions.request) == "function" then missions.request() end
    return true
end

function Q.click(id)
    local now = Q.now()
    if Q.armed ~= nil and Q.armed.id == id and now - Q.armed.at < Q.armMs then
        Q.armed = nil
        return Q.send(id)
    end
    Q.armed = { id = id, at = now }
    Q.metrics.armed = Q.metrics.armed + 1
    return false
end

function Q.drawButton(win, mission, x, y, w, h, a)
    win.hit = win.hit or {}
    win.hit.quit = nil
    if not Q.on() or type(mission) ~= "table" or mission.quit ~= true or mission.state ~= "active" then return end
    local M, Ch = ProjectALife.UI2Missions, ProjectALife.UI2Chrome
    local u = M.kit().fontH(UIFont.Small)
    local btnH = u + Ch.px(14)
    local armed = Q.armed ~= nil and Q.armed.id == mission.id and Q.now() - Q.armed.at < Q.armMs
    local label = armed and M.text("Sure? Click again") or M.text("Abandon")
    local btnW = Ch.buttonWidth(label, UIFont.Small, Ch.px(34))
    local bx, by = x, y + h - btnH
    local mx, my = win:getMouseX(), win:getMouseY()
    local hot = mx >= bx and mx <= bx + btnW and my >= by and my <= by + btnH
    Ch.button(win, bx, by, btnW, btnH, label, "ghost", hot, a, UIFont.Small)
    win.hit.quit = { x = bx, y = by, w = btnW, h = btnH, id = mission.id }
end

function Q.install()
    local M = ProjectALife.UI2Missions
    if Q.installed == true or M == nil or type(M.drawJournalDetail) ~= "function" or M.Journal == nil then return end
    Q.installed = true
    local detail = M.drawJournalDetail
    M.drawJournalDetail = function(win, mission, x, y, w, h, a)
        detail(win, mission, x, y, w, h, a)
        Q.drawButton(win, mission, x, y, w, h, a)
    end
    local journal = M.drawJournal
    if type(journal) == "function" then
        M.drawJournal = function(win)
            if type(win.hit) == "table" then win.hit.quit = nil end
            return journal(win)
        end
    end
    local down = M.Journal.onMouseDown
    function M.Journal:onMouseDown(x, y)
        local r = type(self.hit) == "table" and self.hit.quit or nil
        if r ~= nil and x >= r.x and y >= r.y and x <= r.x + r.w and y <= r.y + r.h then
            Q.click(r.id)
            return true
        end
        return down(self, x, y)
    end
end

Q.install()

return Q
