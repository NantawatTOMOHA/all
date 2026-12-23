LLMModels = LLMModels or {}
LLMModels.pending = nil
LLMModels.pendingTTS = nil
LLMModels.pendingTTSProvider = nil

local function status(msg, optionId)
    if type(LLMTest) == "table" and type(LLMTest.setStatus) == "function" then
        LLMTest.setStatus(optionId or "modelsStatus", msg)
    end
end

local function splitList(text)
    local list = {}
    for line in string.gmatch(tostring(text), "[^\r\n]+") do
        local modelId = string.gsub(line, "^%s+", "")
        modelId = string.gsub(modelId, "%s+$", "")
        if modelId ~= "" then table.insert(list, modelId) end
    end
    return list
end

function LLMModels.fetch()
    local api = LLMConfig.class()
    if api == nil or type(api.models) ~= "function" then
        status(getText("IGUI_StayWithMeLLM_ModelsUnavailable"))
        return
    end
    LLMAgent.configure(true)
    status(getText("IGUI_StayWithMeLLM_ModelsFetching"))
    LLMModels.pending = api.models()
    if LLMModels.pending == nil then
        status(getText("IGUI_StayWithMeLLM_ModelsNoRequest"))
    end
end

function LLMModels.onResult(id, ok, text)
    if id ~= LLMModels.pending then return end
    LLMModels.pending = nil
    if ok ~= "1" then
        status(getText("IGUI_StayWithMeLLM_ModelsFailed", tostring(text)))
        return
    end
    local list = splitList(text)
    if #list == 0 then
        status(getText("IGUI_StayWithMeLLM_ModelsEmpty"))
        return
    end
    table.sort(list)
    status(getText("IGUI_StayWithMeLLM_ModelsCount", #list))
    LLMModelWindow.open(list)
end

function LLMModels.fetchTTS()
    local api = LLMConfig.class()
    if api == nil or type(api.ttsModels) ~= "function" then
        status(getText("IGUI_StayWithMeLLM_ModelsUnavailable"), "ttsStatus")
        return
    end
    if type(LLMVoice) == "table" and type(LLMVoice.configure) == "function" then
        pcall(LLMVoice.configure, true)
    end
    local providerIndex = tonumber(LLMConfig.live("ttsProvider")) or 1
    local row = LLMConfig.ttsRow(providerIndex)
    local url = row.modelListUrl
    if type(url) ~= "string" or url == "" then
        local host = LLMConfig.ttsHostFrom(LLMConfig.live("ttsHost"), providerIndex)
        url = LLMConfig.trim(host)
        while string.sub(url, -1) == "/" do
            url = string.sub(url, 1, -2)
        end
        url = url .. "/models"
    end
    if type(row.modelQuery) == "string" and row.modelQuery ~= "" then
        url = url .. "?" .. row.modelQuery
    end
    status(getText("IGUI_StayWithMeLLM_ModelsFetching"), "ttsStatus")
    LLMModels.pendingTTSProvider = providerIndex
    LLMModels.pendingTTS = api.ttsModels(url, row.modelType or "")
    if LLMModels.pendingTTS == nil then
        LLMModels.pendingTTSProvider = nil
        status(getText("IGUI_StayWithMeLLM_ModelsNoRequest"), "ttsStatus")
    end
end

function LLMModels.onTTSResult(id, ok, text)
    if id ~= LLMModels.pendingTTS then return end
    local providerIndex = LLMModels.pendingTTSProvider
    LLMModels.pendingTTS = nil
    LLMModels.pendingTTSProvider = nil
    if ok ~= "1" then
        status(getText("IGUI_StayWithMeLLM_ModelsFailed", tostring(text)), "ttsStatus")
        return
    end
    local list = LLMModels.filterTTS(text, providerIndex)
    if #list == 0 then
        status(getText("IGUI_StayWithMeLLM_ModelsEmpty"), "ttsStatus")
        return
    end
    table.sort(list)
    status(getText("IGUI_StayWithMeLLM_ModelsCount", #list), "ttsStatus")
    LLMModelWindow.open(list, function(modelId) LLMModels.setTTSModel(modelId) end)
end

function LLMModels.isTTSModel(modelId, providerIndex)
    local lower = string.lower(tostring(modelId or ""))
    if lower == "" then return false end
    local row = LLMConfig.ttsRow(providerIndex)
    if row ~= nil and row.modelAll == true then return true end
    local include = LLMConfig.TTS_MODEL_INCLUDE or {}
    if row ~= nil and type(row.modelInclude) == "table" then include = row.modelInclude end
    local exclude = LLMConfig.TTS_MODEL_EXCLUDE or {}
    if row ~= nil and type(row.modelExclude) == "table" then exclude = row.modelExclude end
    for _, token in ipairs(exclude) do
        if string.find(lower, token, 1, true) ~= nil then return false end
    end
    for _, token in ipairs(include) do
        if string.find(lower, token, 1, true) ~= nil then return true end
    end
    return false
end

function LLMModels.filterTTS(text, providerIndex)
    local list = {}
    local seen = {}
    for _, modelId in ipairs(splitList(text)) do
        if not seen[modelId] and LLMModels.isTTSModel(modelId, providerIndex) then
            seen[modelId] = true
            table.insert(list, modelId)
        end
    end
    return list
end

local function setOptionValue(optionId, value)
    if type(value) ~= "string" or value == "" then return end
    local opts = nil
    pcall(function() opts = PZAPI.ModOptions:getOptions(LLMConfig.MOD_ID) end)
    if opts == nil then return end
    local opt = nil
    pcall(function() opt = opts:getOption(optionId) end)
    if opt == nil then return end
    pcall(function() opt:setValue(value) end)
    LLMConfig.refresh()
end

function LLMModels.setModel(modelId)
    setOptionValue("model", modelId)
end

function LLMModels.setTTSModel(modelId)
    setOptionValue("ttsModel", modelId)
end

function LLMModels.setTTSVoice(voiceId)
    setOptionValue("ttsVoice", voiceId)
end
