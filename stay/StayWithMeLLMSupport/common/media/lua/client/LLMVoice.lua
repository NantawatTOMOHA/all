LLMVoice = LLMVoice or {}
LLMVoice.held = nil
LLMVoice.late = nil
LLMVoice.playing = nil
LLMVoice.testTicket = nil
LLMVoice.testAt = 0
LLMVoice.testPlaying = nil
LLMVoice.voicesTicket = nil
LLMVoice.downUntil = 0

local HOLD_MS = 1500
local LATE_MS = 3000
local COOLDOWN_MS = 30000
local TEST_TIMEOUT_MS = 60000
local RANGE_TILES = 20
local AUTO_COOLDOWN_MS = 3000
local SAMPLE_TEXT = "Testing voice. Can you hear me?"

local function nowMs()
    local now = 0
    pcall(function() now = getTimestampMs() end)
    if type(now) ~= "number" then now = os.time() * 1000 end
    return now
end

local function bodyAlive()
    if type(Bridge) ~= "table" or Bridge.body == nil then return false end
    if type(Bridge.alive) == "function" then
        local ok, alive = pcall(Bridge.alive)
        if not ok or alive ~= true then return false end
    end
    return true
end

local function anchorAlive(a)
    if a == nil then return false end
    local alive = false
    pcall(function() alive = a:isAlive() == true end)
    return alive
end

local function inCarAnchor()
    if type(BridgeCar) ~= "table" or type(BridgeCar.withRed) ~= "function" then return nil end
    if type(BridgeData) ~= "table" or type(BridgeData.owner) ~= "function" then return nil end
    local red = nil
    pcall(function() red = BridgeData.owner() end)
    if red == nil then return nil end
    local ok, inCar = pcall(BridgeCar.withRed, red)
    if not ok or inCar ~= true then return nil end
    if type(BridgeSeatPuppet) == "table" then
        local p = nil
        pcall(function() p = BridgeSeatPuppet.p end)
        if anchorAlive(p) then return p end
    end
    if bodyAlive() then return Bridge.body end
    local car = nil
    pcall(function() car = BridgeCar.car end)
    if car ~= nil then return car end
    return nil
end

local function voiceAnchor()
    local car = inCarAnchor()
    if car ~= nil then return car end
    if bodyAlive() then return Bridge.body end
    return nil
end

local function anchorPos(anchor)
    if anchor == nil then return nil end
    local x, y, z = nil, nil, 0
    pcall(function()
        x = anchor:getX()
        y = anchor:getY()
        z = anchor:getZ()
    end)
    if type(x) ~= "number" or type(y) ~= "number" then return nil end
    if type(z) ~= "number" then z = 0 end
    return x, y, z
end

local function markGap()
    if type(Bridge) == "table" and type(Bridge.markSpeech) == "function" then
        pcall(Bridge.markSpeech)
    end
end

local function soundVolume()
    local v = 1.0
    pcall(function() v = getCore():getRealOptionSoundVolume() end)
    v = tonumber(v) or 1.0
    if v < 0 then v = 0 end
    if v > 1 then v = 1 end
    return v
end

local function volumeFactor()
    if LLMConfig ~= nil and type(LLMConfig.ttsVolume) == "function" then
        return LLMConfig.ttsVolume() / 100
    end
    return 1.0
end

local function normalizeTone(tone)
    if type(tone) ~= "string" then return "" end
    local t = string.lower(tone)
    t = string.gsub(t, "[^%a%d%s%-_']", "")
    t = string.gsub(t, "^%s+", "")
    t = string.gsub(t, "%s+$", "")
    t = string.gsub(t, "%s+", " ")
    if #t > 24 then t = string.sub(t, 1, 24) end
    return t
end

local function cleanText(text, maxChars)
    if type(text) ~= "string" then return "" end
    local s = string.gsub(text, "[\r\n\t]+", " ")
    s = string.gsub(s, "%s+", " ")
    s = string.gsub(s, "^%s+", "")
    s = string.gsub(s, "%s+$", "")
    if s == "" then return "" end
    local limit = tonumber(maxChars) or 600
    if limit < 1 then limit = 600 end
    if #s <= limit then return s end
    local head = string.sub(s, 1, limit)
    local cut = nil
    for i = #head, 1, -1 do
        local c = string.sub(head, i, i)
        if c == "." or c == "!" or c == "?" then
            cut = i
            break
        end
    end
    if cut ~= nil and cut >= math.floor(limit / 3) then
        return string.gsub(string.sub(head, 1, cut), "%s+$", "")
    end
    local space = nil
    for i = #head, 1, -1 do
        if string.sub(head, i, i) == " " then
            space = i
            break
        end
    end
    if space ~= nil and space > 1 then
        return string.gsub(string.sub(head, 1, space - 1), "%s+$", "")
    end
    return head
end

local function parsePlay(res)
    if type(res) ~= "string" then return nil end
    local handle, ms = string.match(res, "^([^|]+)|([^|]+)$")
    if handle == nil or string.sub(handle, 1, 6) ~= "voice-" then return nil end
    return handle, tonumber(ms) or 0
end

local function setVoiceStatus(msg)
    if type(LLMTest) == "table" and type(LLMTest.setStatus) == "function" then
        LLMTest.setStatus("ttsStatus", msg)
    end
end

local function setTestStatus(msg, good)
    if type(LLMTest) == "table" and type(LLMTest.setStatus) == "function" then
        LLMTest.setStatus("ttsStatus", msg)
    end
    if type(LLMVoice.testStatusCb) == "function" then
        pcall(LLMVoice.testStatusCb, msg, good)
    end
end

local function restoreTTS()
    if type(LLMVoice.configure) == "function" then LLMVoice.configure(true) end
end

local function lineShown()
    if type(Bridge) ~= "table" then return true end
    local where = Bridge.lastSpokeWhere
    return where ~= "quiet" and where ~= "grace" and where ~= "blocked"
end

function LLMVoice.writeResponse(text)
    if type(text) ~= "string" then return end
    pcall(function()
        local w = getModStorage():writer("voice/llmresponse.txt")
        if w == nil then return end
        w:write(text)
        w:close()
    end)
end

local function staticVoices(row, model)
    if type(row) ~= "table" then return nil end
    if type(row.voicesByModel) == "table" then
        local list = row.voicesByModel[model]
        if type(list) == "table" and #list > 0 then return list end
        if row.voices == nil then return nil end
    end
    if type(row.voicesModel) == "string" and row.voicesModel ~= "" and row.voicesModel ~= model then
        return nil
    end
    if type(row.voices) == "table" and #row.voices > 0 then return row.voices end
    return nil
end

function LLMVoice.configure(live, overrides)
    local api = LLMConfig.class()
    if api == nil or type(api.ttsConfigure) ~= "function" then return false end
    local function read(id)
        if live then return LLMConfig.live(id) end
        return LLMConfig.get(id)
    end
    local providerIndex = tonumber(read("ttsProvider")) or 1
    local host = LLMConfig.ttsHostFrom(read("ttsHost"), providerIndex)
    local model = LLMConfig.ttsModelFrom(read("ttsModel"), providerIndex)
    local voice = LLMConfig.ttsVoiceFrom(read("ttsVoice"), providerIndex)
    if type(overrides) == "table" then
        local overrideModel = LLMConfig.trim(overrides.model)
        if overrideModel ~= "" then model = overrideModel end
        local overrideVoice = LLMConfig.trim(overrides.voice)
        if overrideVoice ~= "" then voice = overrideVoice end
    end
    local format = LLMConfig.ttsFormatById(read("ttsFormat"))
    local key = LLMConfig.trim(read("ttsApiKey"))
    if key == "" and read("ttsUseChatKey") == true then
        local chatProvider = tonumber(read("provider")) or 1
        local chatHost = LLMConfig.hostFrom(read("host"), chatProvider)
        if LLMConfig.normalizeHost(host) == LLMConfig.normalizeHost(chatHost) then
            key = tostring(read("apiKey") or "")
        end
    end
    local timeout = tonumber(read("timeout")) or 30
    local cacheDays = tonumber(read("ttsCacheDays")) or 7
    if cacheDays < 0 then cacheDays = 0 end
    if cacheDays > 365 then cacheDays = 365 end
    cacheDays = math.floor(cacheDays)
    api.ttsConfigure(host, model, voice, format, key, timeout, cacheDays)
    return true
end

function LLMVoice.enabledFor(kind)
    if type(LLMConfig) ~= "table" then return false end
    local lines = LLMConfig.ttsLines()
    if lines == "off" then return false end
    if kind == "talk" and lines ~= "all" then return false end
    if kind == "auto" and lines ~= "all" then return false end
    if LLMConfig.get("enabled") ~= true then return false end
    if type(Bridge) == "table" and type(Bridge.quiet) == "function" then
        local ok, quiet = pcall(Bridge.quiet)
        if ok and quiet then return false end
    end
    return true
end

local function stopPlaying(api)
    if LLMVoice.playing == nil then return end
    local p = LLMVoice.playing
    LLMVoice.playing = nil
    if api ~= nil and type(api.voiceStop) == "function" then pcall(api.voiceStop, p.handle) end
end

function LLMVoice.start(file, isAuto)
    local api = LLMConfig.class()
    if api == nil or type(api.voicePlay) ~= "function" then return false end
    if type(file) ~= "string" or file == "" then return false end
    stopPlaying(api)
    local x, y, z = anchorPos(voiceAnchor())
    if x == nil then return false end
    local vol = soundVolume() * volumeFactor()
    local res = api.voicePlay(file, x, y, z, vol, RANGE_TILES, false)
    local handle = parsePlay(res)
    if handle == nil then
        print("[LLM] voice play failed: " .. tostring(res))
        return false
    end
    LLMVoice.playing = { handle = handle, file = file, startedAt = nowMs(), auto = isAuto == true }
    return true
end

function LLMVoice.onAutoLine(kind, text, release)
    if type(release) ~= "function" then return false end
    if not LLMVoice.enabledFor("auto") then return false end
    if type(text) ~= "string" or text == "" then return false end
    if voiceAnchor() == nil then return false end
    if type(Bridge) == "table" and type(Bridge.speechGraced) == "function" then
        local ok, graced = pcall(Bridge.speechGraced)
        if ok and graced then return false end
    end
    local now = nowMs()
    if now < (LLMVoice.downUntil or 0) then return false end
    if now < (LLMVoice.autoUntil or 0) then return false end
    local prev = LLMVoice.held
    if prev ~= nil and prev.auto ~= true then return false end
    if LLMVoice.late ~= nil then return false end
    if LLMVoice.playing ~= nil then return false end
    local api = LLMConfig.class()
    if api == nil or type(api.ttsRequest) ~= "function" then return false end
    local clean = cleanText(text, LLMConfig.ttsMaxChars())
    if clean == "" then return false end
    LLMVoice.flushAutoHeld()
    local id = api.ttsRequest(clean, 1.0, "")
    if id == nil then return false end
    LLMVoice.autoUntil = now + AUTO_COOLDOWN_MS
    LLMVoice.held = {
        id = id,
        text = text,
        release = release,
        kind = kind,
        auto = true,
        deadline = now + HOLD_MS,
        startedAt = now,
    }
    markGap()
    return true
end

function LLMVoice.flushAutoHeld()
    local h = LLMVoice.held
    if h == nil or h.auto ~= true then return end
    LLMVoice.held = nil
    if type(h.release) == "function" then pcall(h.release) end
    local api = LLMConfig.class()
    if api ~= nil and type(api.cancel) == "function" and h.id ~= nil then pcall(api.cancel, h.id) end
end

local function releaseHeld(h)
    local released = false
    if type(h.release) == "function" then
        pcall(function()
            h.release()
            released = true
        end)
    end
    return released
end

local function handleTicket(api, id, ok, text)
    local h = LLMVoice.held
    if h ~= nil and h.id == id then
        LLMVoice.held = nil
        if h.auto == true then
            local released = releaseHeld(h)
            if ok == "1" then
                if released and lineShown() then LLMVoice.start(text, true) end
            else
                LLMVoice.downUntil = nowMs() + COOLDOWN_MS
                print("[LLM] voice failed: " .. tostring(text))
            end
            return
        end
        if ok == "1" then
            LLMVoice.start(text)
        else
            LLMVoice.downUntil = nowMs() + COOLDOWN_MS
            print("[LLM] voice failed: " .. tostring(text))
        end
        if type(h.release) == "function" then pcall(h.release) end
        return
    end
    local l = LLMVoice.late
    if l ~= nil and l.id == id then
        LLMVoice.late = nil
        if ok == "1" then
            if l.auto ~= true or l.shown == true then
                LLMVoice.start(text, l.auto == true)
            end
        else
            LLMVoice.downUntil = nowMs() + COOLDOWN_MS
            print("[LLM] voice failed: " .. tostring(text))
        end
    end
end

local function finishTest(api, ok, text)
    LLMVoice.testTicket = nil
    restoreTTS()
    if ok ~= "1" or type(text) ~= "string" or text == "" then
        LLMVoice.writeResponse(tostring(text))
        print("[LLM] voice test failed: " .. tostring(text))
        setTestStatus(getText("IGUI_StayWithMeLLM_TTSTestFailed", tostring(text)), false)
        return
    end
    local res = nil
    if api ~= nil and type(api.voicePlay) == "function" then
        res = api.voicePlay(text, 0, 0, 0, soundVolume() * volumeFactor(), RANGE_TILES, true)
    end
    local handle, ms = parsePlay(res)
    if handle == nil then
        setTestStatus(getText("IGUI_StayWithMeLLM_TTSTestFailed", tostring(res)), false)
        return
    end
    LLMVoice.testPlaying = { handle = handle, endsAt = nowMs() + ms + 500 }
    setTestStatus(getText("IGUI_StayWithMeLLM_TTSTestOk", string.format("%.1f", ms / 1000)), true)
end

local function handleResult(api, id, ok, text)
    if type(id) ~= "string" then return end
    if string.sub(id, 1, 10) == "ttsmodels-" then
        if type(LLMModels) == "table" and type(LLMModels.onTTSResult) == "function" then
            LLMModels.onTTSResult(id, ok, text)
        end
        return
    end
    if string.sub(id, 1, 8) == "ttstest-" then
        if type(LLMTest) == "table" and type(LLMTest.onTTSConnectionResult) == "function" then
            LLMTest.onTTSConnectionResult(id, ok, text)
        end
        return
    end
    if string.sub(id, 1, 10) == "ttsvoices-" then
        LLMVoice.onVoicesResult(id, ok, text)
        return
    end
    if LLMVoice.testTicket ~= nil and id == LLMVoice.testTicket then
        finishTest(api, ok, text)
        return
    end
    handleTicket(api, id, ok, text)
end

function LLMVoice.onPollResult(id, ok, text)
    handleResult(LLMConfig.class(), id, ok, text)
end

function LLMVoice.say(kind, text, release, tone)
    local function releaseNow()
        if type(release) == "function" then pcall(release) end
    end
    if not LLMVoice.enabledFor(kind) then
        releaseNow()
        return false
    end
    if type(text) ~= "string" or text == "" then
        releaseNow()
        return false
    end
    LLMVoice.writeResponse(text)
    if voiceAnchor() == nil then
        releaseNow()
        return false
    end
    local now = nowMs()
    if now < (LLMVoice.downUntil or 0) then
        releaseNow()
        return false
    end
    local api = LLMConfig.class()
    if api == nil or type(api.ttsRequest) ~= "function" then
        releaseNow()
        return false
    end
    local mode = "none"
    if LLMConfig ~= nil and type(LLMConfig.ttsRow) == "function" then
        local row = LLMConfig.ttsRow(tonumber(LLMConfig.get("ttsProvider")) or 1)
        if type(row) == "table" and type(row.toneMode) == "string" then mode = row.toneMode end
    end
    local cleanTone = normalizeTone(tone)
    local limit = LLMConfig.ttsMaxChars()
    local prefix = ""
    local instructions = ""
    if cleanTone ~= "" then
        if mode == "inline" then
            prefix = "[" .. cleanTone .. "] "
            limit = limit - #prefix
            if limit < 20 then limit = 20 end
        elseif mode == "instructions" then
            instructions = "Style: " .. cleanTone .. ". Say the line with this delivery."
        end
    end
    local clean = cleanText(text, limit)
    if clean == "" then
        releaseNow()
        return false
    end
    local requestText = prefix .. clean
    local id = api.ttsRequest(requestText, 1.0, instructions)
    if id == nil then
        releaseNow()
        return false
    end
    if LLMVoice.held ~= nil then
        local prev = LLMVoice.held
        LLMVoice.held = nil
        if type(prev.release) == "function" then pcall(prev.release) end
        if type(api.cancel) == "function" and prev.id ~= nil then pcall(api.cancel, prev.id) end
    end
    LLMVoice.held = {
        id = id,
        text = text,
        release = release,
        kind = kind,
        deadline = now + HOLD_MS,
        startedAt = now,
    }
    markGap()
    return true
end

function LLMVoice.tick()
    local api = LLMConfig.class()
    if api == nil then return end
    local now = nowMs()
    if type(api.ttsPoll) == "function" then
        local r = api.ttsPoll()
        if r ~= nil then
            local id, ok, text = string.match(r, "^([^|]*)|([^|]*)|(.*)$")
            if id ~= nil then
                handleResult(api, id, ok, text)
            end
        end
    end
    if LLMVoice.testTicket ~= nil and now - (LLMVoice.testAt or 0) > TEST_TIMEOUT_MS then
        local ticket = LLMVoice.testTicket
        LLMVoice.testTicket = nil
        if type(api.cancel) == "function" then pcall(api.cancel, ticket) end
        restoreTTS()
        setTestStatus(getText("IGUI_StayWithMeLLM_TTSTestFailed", "timeout"), false)
    end
    if LLMVoice.held ~= nil and now >= LLMVoice.held.deadline then
        local h = LLMVoice.held
        LLMVoice.held = nil
        local released = releaseHeld(h)
        local shown = true
        if h.auto == true then shown = released and lineShown() end
        LLMVoice.late = { id = h.id, deadline = now + LATE_MS, auto = h.auto == true, shown = shown }
    end
    if LLMVoice.late ~= nil and now >= LLMVoice.late.deadline then
        local l = LLMVoice.late
        LLMVoice.late = nil
        if type(api.cancel) == "function" and l.id ~= nil then pcall(api.cancel, l.id) end
    end
    if LLMVoice.playing ~= nil then
        local p = LLMVoice.playing
        local x, y, z = anchorPos(voiceAnchor())
        if x == nil then
            stopPlaying(api)
        else
            local alive = false
            if type(api.voiceUpdate) == "function" then
                alive = api.voiceUpdate(p.handle, x, y, z, soundVolume() * volumeFactor()) == true
            end
            if not alive then LLMVoice.playing = nil end
        end
    end
    if LLMVoice.testPlaying ~= nil and now >= (LLMVoice.testPlaying.endsAt or 0) then
        local tp = LLMVoice.testPlaying
        LLMVoice.testPlaying = nil
        if type(api.voiceStop) == "function" then pcall(api.voiceStop, tp.handle) end
    end
end

function LLMVoice.test(onStatus, overrides)
    LLMVoice.testStatusCb = type(onStatus) == "function" and onStatus or nil
    local api = LLMConfig.class()
    if api == nil or type(api.ttsRequest) ~= "function" then
        setTestStatus(getText("IGUI_StayWithMeLLM_TTSTestUnavailable"), false)
        return
    end
    LLMVoice.stopAll()
    LLMVoice.configure(true, overrides)
    setTestStatus(getText("IGUI_StayWithMeLLM_TTSTestRequested"), nil)
    local id = nil
    if type(api.ttsPreview) == "function" then
        id = api.ttsPreview(SAMPLE_TEXT, 1.0, "")
    else
        id = api.ttsRequest(SAMPLE_TEXT, 1.0, "")
    end
    if id == nil then
        LLMVoice.configure(true)
        setTestStatus(getText("IGUI_StayWithMeLLM_TTSTestUnavailable"), false)
        return
    end
    LLMVoice.testTicket = id
    LLMVoice.testAt = nowMs()
end

function LLMVoice.hasPending()
    return LLMVoice.held ~= nil or LLMVoice.late ~= nil or LLMVoice.testTicket ~= nil
        or LLMVoice.voicesTicket ~= nil or LLMVoice.playing ~= nil or LLMVoice.testPlaying ~= nil
end

local function openVoiceList(list)
    LLMModelWindow.open(list, function(voiceId) LLMModels.setTTSVoice(voiceId) end, {
        onTest = function(voiceId, report)
            LLMVoice.test(report, { voice = voiceId })
        end,
    })
end

function LLMVoice.fetchVoices()
    local providerIndex = tonumber(LLMConfig.live("ttsProvider")) or 1
    local row = LLMConfig.ttsRow(providerIndex)
    local model = LLMConfig.ttsModelFrom(LLMConfig.live("ttsModel"), providerIndex)
    local static = staticVoices(row, model)
    if static ~= nil then
        local list = {}
        for i = 1, #static do list[i] = tostring(static[i]) end
        setVoiceStatus(getText("IGUI_StayWithMeLLM_VoicesCount", #list))
        openVoiceList(list)
        return
    end
    local api = LLMConfig.class()
    if api == nil or type(api.ttsVoices) ~= "function" then
        setVoiceStatus(getText("IGUI_StayWithMeLLM_VoicesUnavailable"))
        return
    end
    if row.voiceApi ~= "openrouter" then
        setVoiceStatus(getText("IGUI_StayWithMeLLM_VoicesUnavailable"))
        return
    end
    LLMVoice.configure(true)
    setVoiceStatus(getText("IGUI_StayWithMeLLM_VoicesFetching"))
    local ticket = api.ttsVoices(model)
    if ticket == nil then
        setVoiceStatus(getText("IGUI_StayWithMeLLM_VoicesNoRequest"))
        return
    end
    LLMVoice.voicesTicket = ticket
end

function LLMVoice.onVoicesResult(id, ok, text)
    if LLMVoice.voicesTicket == nil or id ~= LLMVoice.voicesTicket then return end
    LLMVoice.voicesTicket = nil
    if ok ~= "1" then
        local err = tostring(text)
        if err == "no_voices" then
            setVoiceStatus(getText("IGUI_StayWithMeLLM_VoicesEmpty"))
        else
            setVoiceStatus(getText("IGUI_StayWithMeLLM_VoicesFailed", err))
        end
        return
    end
    local list = {}
    local seen = {}
    for line in string.gmatch(tostring(text), "[^\r\n]+") do
        local v = LLMConfig.trim(line)
        if v ~= "" and not seen[v] then
            seen[v] = true
            list[#list + 1] = v
        end
    end
    if #list == 0 then
        setVoiceStatus(getText("IGUI_StayWithMeLLM_VoicesEmpty"))
        return
    end
    table.sort(list)
    setVoiceStatus(getText("IGUI_StayWithMeLLM_VoicesCount", #list))
    openVoiceList(list)
end

function LLMVoice.stopAll()
    local api = LLMConfig.class()
    if LLMVoice.held ~= nil then
        local h = LLMVoice.held
        LLMVoice.held = nil
        if h.auto == true then releaseHeld(h) end
        if api ~= nil and type(api.cancel) == "function" and h.id ~= nil then pcall(api.cancel, h.id) end
    end
    if LLMVoice.late ~= nil then
        local l = LLMVoice.late
        LLMVoice.late = nil
        if api ~= nil and type(api.cancel) == "function" and l.id ~= nil then pcall(api.cancel, l.id) end
    end
    if LLMVoice.testTicket ~= nil then
        local ticket = LLMVoice.testTicket
        LLMVoice.testTicket = nil
        if api ~= nil and type(api.cancel) == "function" then pcall(api.cancel, ticket) end
    end
    if LLMVoice.voicesTicket ~= nil then
        local ticket = LLMVoice.voicesTicket
        LLMVoice.voicesTicket = nil
        if api ~= nil and type(api.cancel) == "function" then pcall(api.cancel, ticket) end
    end
    if api ~= nil and type(api.voiceStopAll) == "function" then pcall(api.voiceStopAll) end
    LLMVoice.playing = nil
    LLMVoice.testPlaying = nil
    LLMVoice.downUntil = 0
    LLMVoice.autoUntil = 0
end

function LLMVoice.rewriteMode()
    if type(LLMConfig) ~= "table" or type(LLMConfig.quietMode) ~= "function" then return false end
    local ok, mode = pcall(LLMConfig.quietMode)
    return ok and mode == "rewrite"
end

local function canRewriteLine(opts)
    if opts ~= nil and opts.ack == true then return false end
    if type(Bridge) ~= "table" then return false end
    if type(Bridge.quiet) == "function" then
        local ok, quiet = pcall(Bridge.quiet)
        if ok and quiet then return false end
    end
    if type(Bridge.speechGraced) == "function" then
        local ok, graced = pcall(Bridge.speechGraced)
        if ok and graced then return false end
    end
    return voiceAnchor() ~= nil
end

function LLMVoice.deliverRewritten(kind, line, original, opts, raw)
    local text = original
    if LLMVoice.rewriteMode() and type(line) == "string" and line ~= "" then
        text = line
    end
    local released = false
    local function release()
        if released then return end
        released = true
        return raw(text, opts)
    end
    local held = false
    pcall(function()
        held = LLMVoice.onAutoLine(kind, text, release) == true
    end)
    if held then
        if type(Bridge) == "table" then
            Bridge.lastSpokeText = tostring(text)
            Bridge.lastSpokeWhere = "held"
            Bridge.lastSpokeShown = false
        end
        return
    end
    if type(LLMVoice.flushAutoHeld) == "function" then pcall(LLMVoice.flushAutoHeld) end
    release()
end

function LLMVoice.rewriteAuto(kind, text, opts, raw)
    if not LLMVoice.rewriteMode() then return false end
    if not canRewriteLine(opts) then return false end
    if type(LLMTalk) ~= "table" or type(LLMTalk.requestAuto) ~= "function" then return false end
    local accepted = false
    pcall(function()
        accepted = LLMTalk.requestAuto(kind, text, function(line)
            LLMVoice.deliverRewritten(kind, line, text, opts, raw)
        end) == true
    end)
    return accepted
end

function LLMVoice.installSpeechHook()
    if Bridge == nil or type(Bridge.speakText) ~= "function" then return false end
    if Bridge.speakText == LLMVoice.wrappedSpeakText then return true end
    if LLMVoice.rawSpeakText == nil then
        LLMVoice.rawSpeakText = Bridge.speakText
    end
    local raw = LLMVoice.rawSpeakText
    local wrapped = function(text, opts)
        local held = false
        if (LLMVoice.autoSuppress or 0) <= 0 then
            local kind = (opts ~= nil and opts.kind) or "line"
            local rewriting = false
            pcall(function()
                rewriting = LLMVoice.rewriteAuto(kind, text, opts, raw) == true
            end)
            if rewriting then
                if type(Bridge) == "table" then
                    Bridge.lastSpokeText = tostring(text)
                    Bridge.lastSpokeWhere = "held"
                    Bridge.lastSpokeShown = false
                end
                markGap()
                return text
            end
            pcall(function()
                held = LLMVoice.onAutoLine(kind, text, function() return raw(text, opts) end) == true
            end)
        end
        if held then
            if type(Bridge) == "table" then
                Bridge.lastSpokeText = tostring(text)
                Bridge.lastSpokeWhere = "held"
                Bridge.lastSpokeShown = false
            end
            return text
        end
        if type(LLMVoice.flushAutoHeld) == "function" then pcall(LLMVoice.flushAutoHeld) end
        return raw(text, opts)
    end
    LLMVoice.wrappedSpeakText = wrapped
    Bridge.speakText = wrapped
    return true
end

pcall(LLMVoice.installSpeechHook)

if Events ~= nil and Events.OnGameStart ~= nil then
    Events.OnGameStart.Add(function() pcall(LLMVoice.installSpeechHook) end)
end
