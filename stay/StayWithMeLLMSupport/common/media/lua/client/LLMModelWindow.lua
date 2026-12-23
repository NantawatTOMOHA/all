LLMModelWindow = LLMModelWindow or {}
LLMModelWindow.instance = nil
LLMModelWindow.WIDTH = 640
LLMModelWindow.HEIGHT = 480

LLMModelWindow.Panel = ISPanel:derive("LLMModelWindowPanel")

function LLMModelWindow.Panel:createChildren()
    ISPanel.createChildren(self)
    local pad = 10
    local titleH = 18
    local btnH = 26
    local btnW = 120
    local footer = btnH + pad * 2
    local statusH = 0
    if self.onTest ~= nil then
        local fontH = 16
        pcall(function() fontH = getTextManager():getFontHeight(UIFont.Small) end)
        statusH = fontH + 4
    end
    local listW = self.width - pad * 2 - 17
    local listH = self.height - footer - pad * 2 - titleH - statusH
    self.statusX = pad
    self.statusY = pad + titleH + listH + 2

    local list = ISScrollingListBox:new(pad, pad + titleH, listW, listH)
    list:initialise()
    list:instantiate()
    list.itemheight = 18
    list.font = UIFont.Small
    list.drawBorder = true
    list.backgroundColor = { r = 0.05, g = 0.05, b = 0.05, a = 0.9 }
    list:setOnMouseDoubleClick(self, function(panel, modelId)
        LLMModelWindow.pick(modelId)
    end)
    for _, modelId in ipairs(self.models or {}) do
        list:addItem(modelId, modelId)
    end
    self:addChild(list)
    self.list = list

    local by = self.height - btnH - pad
    local use = ISButton:new(self.width - pad - btnW, by, btnW, btnH, getText("IGUI_StayWithMeLLM_BtnUseSelected"), self, LLMModelWindow.Panel.onUse)
    use:initialise()
    self:addChild(use)

    local cancel = ISButton:new(self.width - pad - btnW * 2 - 8, by, btnW, btnH, getText("IGUI_StayWithMeLLM_BtnCancel"), self, LLMModelWindow.Panel.onCancel)
    cancel:initialise()
    self:addChild(cancel)

    if self.onTest ~= nil then
        local test = ISButton:new(pad, by, btnW, btnH, getText("IGUI_StayWithMeLLM_BtnTestVoice"), self, LLMModelWindow.Panel.onTestClick)
        test:initialise()
        self:addChild(test)
    end
end

function LLMModelWindow.Panel:onUse()
    if self.list == nil then return end
    local item = self.list.items[self.list.selected]
    if item == nil then return end
    LLMModelWindow.pick(item.item)
end

function LLMModelWindow.pick(modelId)
    local win = LLMModelWindow.instance
    local callback = nil
    if win ~= nil then callback = win.onPick end
    if type(callback) == "function" then
        pcall(callback, modelId)
    else
        LLMModels.setModel(modelId)
    end
    LLMModelWindow.close()
end

function LLMModelWindow.Panel:onTestClick()
    if self.onTest == nil then return end
    local modelId = nil
    if self.list ~= nil then
        local item = self.list.items[self.list.selected]
        if item ~= nil then modelId = item.item end
    end
    local report = function(msg, good)
        self.statusText = tostring(msg or "")
        self.statusGood = good == true
        self.statusBad = good == false
    end
    pcall(self.onTest, modelId, report)
end

function LLMModelWindow.Panel:onCancel()
    LLMModelWindow.close()
end

function LLMModelWindow.Panel:prerender()
    ISPanel.prerender(self)
    self:drawText(getText("IGUI_StayWithMeLLM_ModelTitle"), 10, 4, 0.9, 0.9, 0.9, 1, UIFont.Small)
    local count = 0
    if self.models ~= nil then count = #self.models end
    self:drawText(getText("IGUI_StayWithMeLLM_ModelHint", count), 90, 4, 0.6, 0.6, 0.6, 1, UIFont.Small)
    if self.onTest ~= nil and type(self.statusText) == "string" and self.statusText ~= "" then
        local r, g, b = 0.75, 0.75, 0.75
        if self.statusGood then
            r, g, b = 0.45, 0.85, 0.45
        elseif self.statusBad then
            r, g, b = 0.95, 0.4, 0.4
        end
        local fitted = self.statusText
        local maxW = self.width - (self.statusX or 10) - 10
        pcall(function()
            local tm = getTextManager()
            if tm:MeasureStringX(UIFont.Small, fitted) > maxW then
                local cut = fitted
                while #cut > 1 and tm:MeasureStringX(UIFont.Small, cut .. "...") > maxW do
                    cut = string.sub(cut, 1, #cut - 1)
                end
                fitted = cut .. "..."
            end
        end)
        self:drawText(fitted, self.statusX or 10, self.statusY or 0, r, g, b, 1, UIFont.Small)
    end
end

function LLMModelWindow.Panel:new(x, y, w, h)
    local o = ISPanel:new(x, y, w, h)
    setmetatable(o, self)
    self.__index = self
    o.background = true
    o.backgroundColor = { r = 0.05, g = 0.05, b = 0.05, a = 0.96 }
    o.borderColor = { r = 0.4, g = 0.4, b = 0.4, a = 1 }
    o.moveWithMouse = true
    return o
end

function LLMModelWindow.open(models, onPick, opts)
    if LLMModelWindow.instance ~= nil then return end
    local sw, sh = 800, 600
    pcall(function() sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight() end)
    local w = math.min(LLMModelWindow.WIDTH, sw - 40)
    local h = math.min(LLMModelWindow.HEIGHT, sh - 80)
    local x = math.floor((sw - w) / 2)
    local y = math.floor((sh - h) / 2)

    local win = LLMModelWindow.Panel:new(x, y, w, h)
    win.models = models or {}
    win.onPick = onPick
    if type(opts) == "table" and type(opts.onTest) == "function" then
        win.onTest = opts.onTest
    end
    win.statusText = nil
    win.statusGood = false
    win.statusBad = false
    win:initialise()
    win:addToUIManager()
    win:setAlwaysOnTop(true)
    LLMModelWindow.instance = win
end

function LLMModelWindow.close()
    local win = LLMModelWindow.instance
    if win == nil then return end
    win:setVisible(false)
    pcall(function() win:removeFromUIManager() end)
    LLMModelWindow.instance = nil
end
