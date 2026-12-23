LLMTest = LLMTest or {}
LLMTest.pending = nil
LLMTest.ttsPending = nil
LLMTest.bridgeNum = nil
LLMTest.bridgeAt = 0
LLMTest.lastError = nil
LLMTest.lastTTSError = nil

local function inGame()
    local ok = false
    pcall(function()
        ok = MainScreen ~= nil and MainScreen.instance ~= nil and MainScreen.instance.inGame == true
    end)
    return ok
end

local function player()
    local p = nil
    pcall(function() p = getPlayer() end)
    if p == nil then pcall(function() p = getSpecificPlayer(0) end) end
    return p
end

local function openErrorWindow(title, text)
    if type(LLMPromptWindow) ~= "table" or type(LLMPromptWindow.openReadOnly) ~= "function" then return false end
    local ok = pcall(LLMPromptWindow.openReadOnly, title, text)
    return ok
end

local function report(msg, good, popup)
    print("[LLM] " .. tostring(msg))
    pcall(function() BridgeChat.addLine("LLM", tostring(msg), 0.6, 0.9, 0.6) end)
    if popup ~= true then return end
    if not inGame() then return end
    if not good then
        if openErrorWindow(getText("IGUI_StayWithMeLLM_ErrorTitle"), tostring(msg)) then return end
    elseif BridgeWarn ~= nil and type(BridgeWarn.show) == "function" then
        local shown = pcall(BridgeWarn.show, tostring(msg))
        if shown then return end
    end
    local p = player()
    if p ~= nil then
        pcall(function()
            if good then
                HaloTextHelper.addGoodText(p, tostring(msg))
            else
                HaloTextHelper.addBadText(p, tostring(msg))
            end
        end)
    end
end

function LLMTest.setStatus(optionId, msg)
    local opts = nil
    pcall(function() opts = PZAPI.ModOptions:getOptions(LLMConfig.MOD_ID) end)
    if opts == nil then return false end
    local opt = nil
    pcall(function() opt = opts:getOption(optionId) end)
    if opt == nil then return false end
    pcall(function() opt:setValue(msg) end)
    if opt.element == nil then return false end
    local visible = false
    pcall(function() visible = opt.element:isReallyVisible() end)
    return visible
end

function LLMTest.connection()
    LLMTest.lastError = nil
    local api = LLMConfig.class()
    if api == nil or type(api.test) ~= "function" then
        local msg = getText("IGUI_StayWithMeLLM_TestUnavailable")
        LLMTest.lastError = msg
        local visible = LLMTest.setStatus("testStatus", msg)
        report(msg, false, not visible)
        return
    end
    LLMAgent.configure(true)
    local provider = tonumber(LLMConfig.live("provider")) or 1
    local level = LLMConfig.reasoning(LLMConfig.live("reasoning"))
    local dialect = LLMConfig.reasoningDialect(provider)
    LLMTest.setStatus("testStatus", getText("IGUI_StayWithMeLLM_TestTesting"))
    LLMTest.pending = api.test(level, dialect)
    if LLMTest.pending == nil then
        local msg = getText("IGUI_StayWithMeLLM_TestNoRequest")
        LLMTest.lastError = msg
        local visible = LLMTest.setStatus("testStatus", msg)
        report(msg, false, not visible)
        return
    end
    report(getText("IGUI_StayWithMeLLM_TestRequested"), true, false)
end

function LLMTest.onResult(id, ok, text)
    if id ~= LLMTest.pending then return end
    LLMTest.pending = nil
    local msg
    local good = ok == "1"
    local raw = tostring(text)
    if not good and raw == "empty reply" then
        good = true
        msg = getText("IGUI_StayWithMeLLM_TestOkEmpty")
    elseif good then
        msg = getText("IGUI_StayWithMeLLM_TestOk", raw)
    else
        msg = getText("IGUI_StayWithMeLLM_TestFailed", raw)
    end
    if not good and LLMStore ~= nil and type(LLMStore.writeLLMResponse) == "function" then
        pcall(LLMStore.writeLLMResponse, raw)
    end
    if good then
        LLMTest.lastError = nil
    else
        LLMTest.lastError = raw
    end
    local visible = LLMTest.setStatus("testStatus", msg)
    report(msg, good, not visible)
end

function LLMTest.showError()
    local text = LLMTest.lastError
    local title = getText("IGUI_StayWithMeLLM_ErrorTitle")
    if type(text) ~= "string" or text == "" then
        text = getText("IGUI_StayWithMeLLM_NoError")
    end
    if openErrorWindow(title, tostring(text)) then return true end
    report(tostring(text), false, true)
    return true
end

function LLMTest.showTTSError()
    local text = LLMTest.lastTTSError
    local title = getText("IGUI_StayWithMeLLM_TTSErrorTitle")
    if type(text) ~= "string" or text == "" then
        text = getText("IGUI_StayWithMeLLM_TTSNoError")
    end
    if openErrorWindow(title, tostring(text)) then return true end
    report(tostring(text), false, true)
    return true
end

function LLMTest.ttsConnection()
    LLMTest.lastTTSError = nil
    local api = LLMConfig.class()
    if api == nil or type(api.ttsTest) ~= "function" then
        local msg = getText("IGUI_StayWithMeLLM_TTSTestConnUnavailable")
        LLMTest.lastTTSError = msg
        local visible = LLMTest.setStatus("ttsConnStatus", msg)
        report(msg, false, not visible)
        return
    end
    if type(LLMVoice) == "table" and type(LLMVoice.configure) == "function" then
        pcall(LLMVoice.configure, true)
    end
    LLMTest.setStatus("ttsConnStatus", getText("IGUI_StayWithMeLLM_TTSTestConnRequested"))
    LLMTest.ttsPending = api.ttsTest()
    if LLMTest.ttsPending == nil then
        local msg = getText("IGUI_StayWithMeLLM_TTSTestConnNoRequest")
        LLMTest.lastTTSError = msg
        local visible = LLMTest.setStatus("ttsConnStatus", msg)
        report(msg, false, not visible)
        return
    end
    report(getText("IGUI_StayWithMeLLM_TTSTestConnRequested"), true, false)
end

function LLMTest.onTTSConnectionResult(id, ok, text)
    if id ~= LLMTest.ttsPending then return end
    LLMTest.ttsPending = nil
    local good = ok == "1"
    local raw = tostring(text)
    local msg
    if good then
        msg = getText("IGUI_StayWithMeLLM_TTSTestConnOk")
    else
        msg = getText("IGUI_StayWithMeLLM_TTSTestConnFailed", raw)
    end
    if not good then
        LLMTest.lastTTSError = raw
        if type(LLMVoice) == "table" and type(LLMVoice.writeResponse) == "function" then
            pcall(LLMVoice.writeResponse, raw)
        end
    else
        LLMTest.lastTTSError = nil
    end
    local visible = LLMTest.setStatus("ttsConnStatus", msg)
    report(msg, good, not visible)
end

function LLMTest.bridge()
    LLMTest.setStatus("bridgeStatus", getText("IGUI_StayWithMeLLM_TestTesting"))
    LLMTest.bridgeNum = LLMBridge.append("say LLM bridge test")
    pcall(function() LLMTest.bridgeAt = getTimestampMs() end)
    if LLMTest.bridgeNum == nil then
        local visible = LLMTest.setStatus("bridgeStatus", getText("IGUI_StayWithMeLLM_BridgeNoWrite"))
        report(getText("IGUI_StayWithMeLLM_BridgeNoWrite"), false, not visible)
    else
        report(getText("IGUI_StayWithMeLLM_BridgeSent", tostring(LLMTest.bridgeNum)), true, false)
    end
end

function LLMTest.pollBridge()
    if LLMTest.bridgeNum == nil then return end
    local now = 0
    pcall(function() now = getTimestampMs() end)
    if now - LLMTest.bridgeAt < 1000 then return end
    local found = LLMBridge.readResult(LLMTest.bridgeNum)
    if found == nil then return end
    local msg = getText("IGUI_StayWithMeLLM_BridgeResult", tostring(found))
    local visible = LLMTest.setStatus("bridgeStatus", msg)
    report(msg, true, not visible)
    LLMTest.bridgeNum = nil
end

Events.OnTick.Add(LLMTest.pollBridge)
Events.OnTickEvenPaused.Add(LLMTest.pollBridge)

local function routeChatResult(id, ok, text)
    if string.sub(id, 1, 5) == "test-" then
        LLMTest.onResult(id, ok, text)
    elseif string.sub(id, 1, 7) == "models-" then
        if type(LLMModels) == "table" and type(LLMModels.onResult) == "function" then
            LLMModels.onResult(id, ok, text)
        end
    elseif string.sub(id, 1, 10) == "ttsmodels-" then
        if type(LLMModels) == "table" and type(LLMModels.onTTSResult) == "function" then
            LLMModels.onTTSResult(id, ok, text)
        end
    else
        LLMAgent.onResult(id, ok, text)
    end
end

local function pollTestConnection()
    local ttsModelsPending = type(LLMModels) == "table" and LLMModels.pendingTTS ~= nil
    local ttsTestPending = LLMTest.ttsPending ~= nil
    local voicePending = type(LLMVoice) == "table" and type(LLMVoice.hasPending) == "function" and LLMVoice.hasPending()
    local ttsPending = ttsModelsPending or ttsTestPending or voicePending
    local chatPending = LLMTest.pending ~= nil or (LLMModels ~= nil and LLMModels.pending ~= nil)
    if not chatPending and not ttsPending then return end
    local api = LLMConfig.class()
    if api == nil then return end
    if chatPending and type(api.poll) == "function" then
        local r = api.poll()
        if r ~= nil then
            local id, ok, text = string.match(r, "^([^|]*)|([^|]*)|(.*)$")
            if id ~= nil then routeChatResult(id, ok, text) end
        end
    end
    if ttsPending and type(api.ttsPoll) == "function" then
        local r = api.ttsPoll()
        if r ~= nil then
            local id, ok, text = string.match(r, "^([^|]*)|([^|]*)|(.*)$")
            if id ~= nil then
                if string.sub(id, 1, 10) == "ttsmodels-" then
                    if type(LLMModels) == "table" and type(LLMModels.onTTSResult) == "function" then
                        LLMModels.onTTSResult(id, ok, text)
                    end
                elseif type(LLMVoice) == "table" and type(LLMVoice.onPollResult) == "function" then
                    LLMVoice.onPollResult(id, ok, text)
                end
            end
        end
    end
end
Events.OnTickEvenPaused.Add(pollTestConnection)

function LLMTest.resetPrompt()
    local def = LLMConfig.defaults.systemPrompt
    if type(def) ~= "string" or def == "" then
        report(getText("IGUI_StayWithMeLLM_ResetNoDefault"), false, true)
        return
    end
    local decoded = string.gsub(def, "\\n", "\n")
    local session = false
    if LLMStore ~= nil and type(LLMStore.writeSettings) == "function" then
        pcall(LLMStore.init)
        if LLMStore.dir ~= nil then
            session = true
            pcall(LLMStore.writeSettings, {
                model = LLMConfig.get("model"),
                temperature = LLMConfig.get("temperature"),
                maxTokens = LLMConfig.get("maxTokens"),
                systemPrompt = decoded,
            })
        end
    end
    if not session then
        local opts = nil
        pcall(function() opts = PZAPI.ModOptions:getOptions(LLMConfig.MOD_ID) end)
        if opts == nil then
            report(getText("IGUI_StayWithMeLLM_ResetOptionsMissing"), false, true)
            return
        end
        local opt = nil
        pcall(function() opt = opts:getOption("systemPrompt") end)
        if opt == nil then
            report(getText("IGUI_StayWithMeLLM_ResetPromptMissing"), false, true)
            return
        end
        pcall(function() opt:setValue(def) end)
        pcall(function() PZAPI.ModOptions:save() end)
    end
    LLMConfig.refresh()
    report(getText("IGUI_StayWithMeLLM_ResetDone"), true, true)
end