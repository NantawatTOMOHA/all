require "ISUI/ISCollapsableWindow"
require "ISUI/ISButton"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/UI2/ALifeUI2ChromeWin"

ProjectALife = ProjectALife or {}

local Paper = ISCollapsableWindow:derive("ALifeNoveltyPaper")
ProjectALife.NoveltyPaper = Paper
Paper.instance = nil
Paper.metrics = { opened = 0, built = 0 }

local Chrome = ProjectALife.UI2Chrome
local Kit = ProjectALife.UI2Kit

function Paper.tone(name)
    local c = ProjectALife.UI2Theme.skin("misc")
    if name == "warn" then return c.optImportant end
    if name == "bad" then return c.optRisky end
    if name == "good" then return c.green end
    if name == "dim" then return c.dim end
    return c.text
end

function Paper.layout(spec, width)
    local font = UIFont.Small
    local lineH = Kit.fontH(font) + 2
    local out, y = {}, 0
    local inner = width - 40
    for _, line in ipairs(spec.lines or {}) do
        for _, part in ipairs(Kit.wrap(font, line, inner)) do
            out[#out + 1] = { kind = "line", text = part, y = y }
            y = y + lineH
        end
        y = y + 4
    end
    for _, row in ipairs(spec.rows or {}) do
        if row.kind == "head" then
            y = y + 6
            out[#out + 1] = { kind = "head", text = row.text, y = y }
            y = y + lineH + 6
        else
            local parts = Kit.wrap(font, row.text, inner - 12)
            for index, part in ipairs(parts) do
                out[#out + 1] = { kind = "row", text = part, y = y, tone = row.tone, first = index == 1 }
                y = y + lineH
            end
            y = y + 3
        end
    end
    Paper.metrics.built = Paper.metrics.built + 1
    return out, y
end

function Paper:new(x, y, width, height, spec)
    local window = ISCollapsableWindow.new(self, x, y, width, height)
    window.title = tostring(spec.title or "")
    window.spec = spec
    window:setResizable(false)
    return window
end

function Paper:createChildren()
    ISCollapsableWindow.createChildren(self)
    self.entries, self.contentH = Paper.layout(self.spec, self.width)
    self.closeText = ProjectALife.Text.ui("Close")
    self.doneButton = ISButton:new(self.width - 100, self.height - 32, 88, 24, string.upper(self.closeText), self, Paper.onClose)
    self.doneButton:initialise()
    self.doneButton:instantiate()
    self:addChild(self.doneButton)
    Chrome.skinWindow(self, true)
    Chrome.skinButton(self.doneButton, "primary")
end

function Paper.onClose(window)
    window:close()
end

function Paper:prerender()
    Chrome.framePre(self)
end

function Paper:render()
    Chrome.framePost(self)
    local T = ProjectALife.UI2Theme.skin("misc")
    local top = Chrome.barHeight(self) + 12
    for _, entry in ipairs(self.entries or {}) do
        local y = top + entry.y
        if entry.kind == "head" then
            Chrome.section(self, 16, y, self.width - 32, entry.text, 1, UIFont.Small, T.optKeyEdge)
        elseif entry.kind == "row" then
            local c = Paper.tone(entry.tone)
            if entry.first then self:drawRect(16, y + 2, 3, 10, 0.95, c.r, c.g, c.b) end
            self:drawText(entry.text, 28, y, c.r, c.g, c.b, 1, UIFont.Small)
        else
            self:drawText(entry.text, 20, y, T.text.r, T.text.g, T.text.b, 1, UIFont.Small)
        end
    end
end

function Paper:close()
    Paper.instance = nil
    self:removeFromUIManager()
end

function Paper.open(spec)
    if type(spec) ~= "table" or type(getCore) ~= "function" then return nil end
    if Paper.instance ~= nil then Paper.instance:close() end
    local entries, content = Paper.layout(spec, 360)
    local width = 360
    local height = math.min(getCore():getScreenHeight() - 40, content + 96)
    local window = Paper:new(math.floor((getCore():getScreenWidth() - width) / 2),
        math.floor((getCore():getScreenHeight() - height) / 2), width, height, spec)
    window:initialise()
    window:addToUIManager()
    Paper.instance = window
    Paper.metrics.opened = Paper.metrics.opened + 1
    return window
end

return Paper
