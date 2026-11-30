require "ProjectALife/Core/ALifeText"
require "ProjectALife/UI2/ALifeUI2Talk"
require "ProjectALife/UI2/ALifeUI2Answer"
require "ProjectALife/UI2/ALifeTalkSurface"
require "ProjectALife/UI2/ALifeUI2TalkTone"

ProjectALife = ProjectALife or {}

local Ask = { metrics = { attached = 0, answered = 0, expired = 0, closedByServer = 0, replaced = 0 } }
ProjectALife.UI2TalkAsk = Ask

local Talk2 = ProjectALife.UI2Talk
local W = Talk2 ~= nil and Talk2.Window or nil
if W == nil then return Ask end

function Ask.rows(embed)
    local rows = {}
    for _, option in ipairs(embed.options) do
        rows[#rows + 1] = { id = "ASK_" .. option.id, text = Talk2.text(option.label), visitor = true, ui2 = {}, askOption = option,
            tone = ProjectALife.UI2TalkTone.of({ id = option.id, tone = option.tone }) }
    end
    return rows
end

function Ask.attach(win, ask)
    if win == nil or type(ask) ~= "table" or type(ask.options) ~= "table" or #ask.options == 0 then return false end
    if win.askEmbed ~= nil then
        Ask.metrics.replaced = Ask.metrics.replaced + 1
    else
        win.askSlots = win.choiceSlots
    end
    win.askEmbed = ask
    win.choiceSlots = math.max(win.askSlots or 4, #ask.options)
    win.page, win.cursor = 1, 1
    if ask.text ~= nil and ask.text ~= "" and type(win.append) == "function" then
        win:append(ask.text, ask.name or win.npcName)
    end
    Ask.metrics.attached = Ask.metrics.attached + 1
    win:refreshChoices()
    return true
end

function Ask.detach(win, reason)
    if win == nil or win.askEmbed == nil then return false end
    win.askEmbed = nil
    win.choiceSlots = win.askSlots or win.choiceSlots
    win.askSlots = nil
    win.page, win.cursor = 1, 1
    if reason == "timeout" then Ask.metrics.expired = Ask.metrics.expired + 1 end
    if reason == "answered" then Ask.metrics.answered = Ask.metrics.answered + 1 end
    if type(win.refreshChoices) == "function" then win:refreshChoices() end
    return true
end

function Ask.current()
    local win = ProjectALife.TalkSurface.windowOf(nil)
    if win ~= nil and win.askEmbed ~= nil then return win end
    return nil
end

function Ask.onClose(id, reason)
    local win = Ask.current()
    if win == nil or tostring(win.askEmbed.id) ~= tostring(id) then return false end
    Ask.metrics.closedByServer = Ask.metrics.closedByServer + 1
    return Ask.detach(win, reason)
end

function Ask.pick(win, choice)
    local embed = win.askEmbed
    local option = choice.askOption
    if embed == nil or option == nil then return false end
    local answer = ProjectALife.UI2Answer
    if type(win.append) == "function" then win:append(choice.text, ProjectALife.Text.ui("You")) end
    local sent
    if option.via == "emote" then sent = answer.sendEmote(option) else sent = answer.sendChoice(embed, option) end
    Ask.detach(win, "answered")
    return sent == true
end

local previousAvailable = W.available
function W:available(topic)
    local embed = self.askEmbed
    if embed == nil then return previousAvailable(self, topic) end
    if topic ~= self.topic then return {} end
    self.marks = {}
    return Ask.rows(embed)
end

local previousChoose = W.choose
function W:choose(button)
    local choice = button ~= nil and button.choice or nil
    if choice ~= nil and choice.askOption ~= nil then return Ask.pick(self, choice) end
    return previousChoose(self, button)
end

local previousUpdate = W.update
function W:update()
    previousUpdate(self)
    local embed = self.askEmbed
    if embed ~= nil and type(getTimestampMs) == "function" and getTimestampMs() >= embed.untilMs then Ask.detach(self, "timeout") end
end

return Ask
