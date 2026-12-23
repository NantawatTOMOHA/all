LLMPromptWindow = LLMPromptWindow or {}

LLMPromptWindow.instance = nil
LLMPromptWindow.WIDTH = 720
LLMPromptWindow.HEIGHT = 560
LLMPromptWindow.LINES = 40
LLMPromptWindow.LIMIT = 20000

local function getOption()
    local opt = nil
    pcall(function()
        local opts = PZAPI.ModOptions:getOptions(LLMConfig.MOD_ID)
        if opts ~= nil then opt = opts:getOption("systemPrompt") end
    end)
    return opt
end

local function currentText()
    local text = nil
    pcall(function() text = LLMConfig.get("systemPrompt") end)
    if type(text) ~= "string" or text == "" then
        text = LLMConfig.defaults.systemPrompt or ""
    end
    return text
end

local function applyText(raw)
    if type(raw) ~= "string" then return false end
    local escaped = string.gsub(raw, "[\r\n]+", "\\n")
    local session = false
    if LLMStore ~= nil and type(LLMStore.writeSettings) == "function" then
        pcall(LLMStore.init)
        if LLMStore.dir ~= nil then
            session = true
            pcall(LLMStore.writeSettings, {
                model = LLMConfig.get("model"),
                temperature = LLMConfig.get("temperature"),
                maxTokens = LLMConfig.get("maxTokens"),
                systemPrompt = raw,
            })
        end
    end
    if not session then
        local opt = getOption()
        if opt ~= nil then
            pcall(function() opt.value = escaped end)
            if opt.element ~= nil then
                pcall(function() opt.element:setText(escaped) end)
            end
        end
        pcall(function() PZAPI.ModOptions:save() end)
    end
    LLMConfig.refresh()
    return true
end

LLMPromptWindow.Panel = ISPanel:derive("LLMPromptWindowPanel")

function LLMPromptWindow.Panel:createChildren()
    ISPanel.createChildren(self)
    local pad = 10
    local titleH = 18
    local btnH = 26
    local btnW = 110
    local footer = btnH + pad * 2
    local entryW = self.width - pad * 2 - 17
    local entryH = self.height - footer - pad * 2 - titleH
    local readOnly = self.readOnly == true

    local box = ISTextEntryBox:new("", pad, pad + titleH, entryW, entryH)
    box:initialise()
    box:instantiate()
    box:setMultipleLine(true)
    box:setEditable(not readOnly)
    box.javaObject:setMaxLines(LLMPromptWindow.LINES)
    box:setText(self.startText or "")
    local api = LLMConfig.class()
    if api ~= nil and type(api.setTextLimit) == "function" then
        pcall(api.setTextLimit, box.javaObject, LLMPromptWindow.LIMIT)
    end
    pcall(function() box:addScrollBars(false) end)
    self:addChild(box)
    self.box = box

    local by = self.height - btnH - pad
    if readOnly then
        local close = ISButton:new(self.width - pad - btnW, by, btnW, btnH, getText("IGUI_StayWithMeLLM_BtnClose"), self, LLMPromptWindow.Panel.onClose)
        close:initialise()
        self:addChild(close)
        return
    end
    local save = ISButton:new(self.width - pad - btnW, by, btnW, btnH, getText("IGUI_StayWithMeLLM_BtnSave"), self, LLMPromptWindow.Panel.onSave)
    save:initialise()
    self:addChild(save)

    local cancel = ISButton:new(self.width - pad - btnW * 2 - 8, by, btnW, btnH, getText("IGUI_StayWithMeLLM_BtnCancel"), self, LLMPromptWindow.Panel.onCancel)
    cancel:initialise()
    self:addChild(cancel)

    local reset = ISButton:new(pad, by, btnW, btnH, getText("IGUI_StayWithMeLLM_BtnResetDefault"), self, LLMPromptWindow.Panel.onReset)
    reset:initialise()
    self:addChild(reset)
end

function LLMPromptWindow.Panel:onSave()
    local raw = ""
    if self.box ~= nil then raw = self.box:getInternalText() or "" end
    applyText(raw)
    LLMPromptWindow.close()
end

function LLMPromptWindow.Panel:onCancel()
    LLMPromptWindow.close()
end

function LLMPromptWindow.Panel:onClose()
    LLMPromptWindow.close()
end

function LLMPromptWindow.Panel:onReset()
    if self.box ~= nil then
        local def = LLMConfig.defaults.systemPrompt or ""
        self.box:setText(string.gsub(def, "\\n", "\n"))
    end
end

function LLMPromptWindow.Panel:prerender()
    ISPanel.prerender(self)
    if self.readOnly == true then
        self:drawText(tostring(self.windowTitle or getText("IGUI_StayWithMeLLM_ErrorTitle")), 10, 4, 0.9, 0.9, 0.9, 1, UIFont.Small)
        return
    end
    self:drawText(getText("IGUI_StayWithMeLLM_PromptTitle"), 10, 4, 0.9, 0.9, 0.9, 1, UIFont.Small)
    self:drawText(getText("IGUI_StayWithMeLLM_PromptHint"), 130, 4, 0.6, 0.6, 0.6, 1, UIFont.Small)
end

function LLMPromptWindow.Panel:new(x, y, w, h)
    local o = ISPanel:new(x, y, w, h)
    setmetatable(o, self)
    self.__index = self
    o.background = true
    o.backgroundColor = { r = 0.05, g = 0.05, b = 0.05, a = 0.96 }
    o.borderColor = { r = 0.4, g = 0.4, b = 0.4, a = 1 }
    o.moveWithMouse = true
    return o
end

function LLMPromptWindow.open()
    if LLMPromptWindow.instance ~= nil then return end
    local sw, sh = 800, 600
    pcall(function() sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight() end)
    local w = math.min(LLMPromptWindow.WIDTH, sw - 40)
    local h = math.min(LLMPromptWindow.HEIGHT, sh - 80)
    local x = math.floor((sw - w) / 2)
    local y = math.floor((sh - h) / 2)

    local win = LLMPromptWindow.Panel:new(x, y, w, h)
    win.startText = currentText()
    win:initialise()
    win:addToUIManager()
    win:setAlwaysOnTop(true)
    LLMPromptWindow.instance = win
end

function LLMPromptWindow.openReadOnly(title, text)
    if LLMPromptWindow.instance ~= nil then return end
    local sw, sh = 800, 600
    pcall(function() sw, sh = getCore():getScreenWidth(), getCore():getScreenHeight() end)
    local w = math.min(LLMPromptWindow.WIDTH, sw - 40)
    local h = math.min(LLMPromptWindow.HEIGHT, sh - 80)
    local x = math.floor((sw - w) / 2)
    local y = math.floor((sh - h) / 2)

    local win = LLMPromptWindow.Panel:new(x, y, w, h)
    win.startText = tostring(text or "")
    win.readOnly = true
    win.windowTitle = tostring(title or getText("IGUI_StayWithMeLLM_ErrorTitle"))
    win:initialise()
    win:addToUIManager()
    win:setAlwaysOnTop(true)
    LLMPromptWindow.instance = win
end

function LLMPromptWindow.close()
    local win = LLMPromptWindow.instance
    if win == nil then return end
    win:setVisible(false)
    pcall(function() win:removeFromUIManager() end)
    LLMPromptWindow.instance = nil
end
