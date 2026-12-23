LLMAgent = LLMAgent or {}
LLMAgent.pending = nil
LLMAgent.pendingText = nil
LLMAgent.pendingKind = nil
LLMAgent.pendingAt = nil
LLMAgent.pendingTalk = nil
LLMAgent.lastSeq = 0
LLMAgent.lastAt = 0
LLMAgent.count = 0
LLMAgent.on = false
LLMAgent.frame = 0
LLMAgent.errorAt = 0

local TICK_EVERY = 10
local CONFIG_EVERY = 30
local RESPOND_RANGE = 15
local gateAllows = 0
local gateSkips = 0
local gateLast = nil

local DEFAULT_SYSTEM = "You are %s, a survivor in Project Zomboid. Reply in one short sentence, in character. No logs, numbers, coordinates, or narration."

local function systemPrompt(name)
    local text = LLMConfig.get("systemPrompt")
    if type(text) ~= "string" or text == "" then text = DEFAULT_SYSTEM end
    local ok, out = pcall(string.format, text, name)
    if ok and type(out) == "string" and out ~= "" then return out end
    local safe = string.gsub(text, "%%s", function() return name end)
    safe = string.gsub(safe, "%%%%", "%%")
    if safe == "" then return string.format(DEFAULT_SYSTEM, name) end
    return safe
end

LLMAgent.systemPrompt = systemPrompt

local function noteGate(allowed, reason)
    if allowed then
        gateAllows = gateAllows + 1
    else
        gateSkips = gateSkips + 1
    end
    local key = (allowed and "1|" or "0|") .. tostring(reason)
    if key ~= gateLast then
        gateLast = key
        print("[LLM] gate allowed=" .. (allowed and "1" or "0") .. " reason=" .. tostring(reason)
            .. " allows=" .. tostring(gateAllows) .. " skips=" .. tostring(gateSkips))
    end
end

function LLMAgent.canRespond()
    if Bridge == nil then
        noteGate(false, "no_bridge")
        return false
    end
    local red = nil
    if type(BridgeData) == "table" and type(BridgeData.owner) == "function" then
        local ok, p = pcall(BridgeData.owner)
        if ok then red = p end
    end
    if red == nil then
        noteGate(false, "no_player")
        return false
    end
    if BridgeCar ~= nil and type(BridgeCar.withRed) == "function" then
        local okCar, inCar = pcall(BridgeCar.withRed, red)
        if okCar and inCar == true then
            noteGate(true, "in_car")
            return true
        end
    end
    if type(Bridge.alive) ~= "function" then
        noteGate(false, "despawned")
        return false
    end
    local okAlive, alive = pcall(Bridge.alive)
    if not okAlive or alive ~= true then
        noteGate(false, "despawned")
        return false
    end
    if Bridge.body == nil then
        noteGate(false, "despawned")
        return false
    end
    if type(Bridge.ownerNearBody) ~= "function" then
        noteGate(false, "no_distance_owner")
        return false
    end
    local okNear, near = pcall(Bridge.ownerNearBody, Bridge.body, red, RESPOND_RANGE)
    if okNear and near == true then
        noteGate(true, "in_range")
        return true
    end
    noteGate(false, "out_of_range")
    return false
end

function LLMAgent.configure(live)
    local api = LLMConfig.class()
    if api == nil or type(api.configure) ~= "function" then return false end
    local function read(id)
        if live then return LLMConfig.live(id) end
        return LLMConfig.get(id)
    end
    local provider = tonumber(read("provider")) or 1
    local host = LLMConfig.hostFrom(read("host"), provider)
    local model = tostring(read("model") or "")
    local apiKey = tostring(read("apiKey") or "")
    local timeout = tonumber(read("timeout")) or 30
    api.configure(provider, host, model, apiKey, timeout)
    return true
end

function LLMAgent.name()
    local name = nil
    pcall(function() name = BridgeChat.companionName() end)
    if type(name) ~= "string" or name == "" then name = "the companion" end
    return name
end

function LLMAgent.speakError(reason)
    local now = 0
    pcall(function() now = getTimestampMs() end)
    if now - (LLMAgent.errorAt or 0) < 30000 then return end
    LLMAgent.errorAt = now
    print("[LLM] " .. tostring(reason))
    if not LLMAgent.canRespond() then return end
    local text = "Something's wrong with my voice. Check the LLM settings."
    if Bridge ~= nil and type(Bridge.say) == "function" then
        pcall(Bridge.say, text)
    elseif Bridge ~= nil and type(Bridge.speakText) == "function" then
        if type(LLMVoice) == "table" then LLMVoice.autoSuppress = (LLMVoice.autoSuppress or 0) + 1 end
        pcall(Bridge.speakText, text)
        if type(LLMVoice) == "table" then LLMVoice.autoSuppress = math.max(0, (LLMVoice.autoSuppress or 1) - 1) end
    end
end

function LLMAgent.enable()
    if type(LLMTalk) == "table" and type(LLMTalk.cancel) == "function" then pcall(LLMTalk.cancel, "reset") end
    LLMAgent.on = true
    LLMAgent.pending = nil
    LLMAgent.pendingText = nil
    LLMAgent.pendingKind = nil
    LLMAgent.pendingAt = nil
    LLMAgent.pendingTalk = nil
    LLMAgent.count = 0
    gateAllows, gateSkips, gateLast = 0, 0, nil
    LLMStore.init()
    if not LLMAgent.configure() then LLMAgent.speakError("LLM configure failed") end
    if type(LLMVoice) == "table" and type(LLMVoice.configure) == "function" then pcall(LLMVoice.configure) end
    local mode = LLMConfig.quietMode()
    LLMBridge.quiet(mode == "quiet")
    LLMAgent.quietApplied = mode
    if Bridge ~= nil then
        Bridge.talkNoise = LLMConfig.talkNoise()
        Bridge.talkWhisper = LLMConfig.get("talkWhisper") == true
    end
    LLMBridge.diagOn()
    local _, max = LLMBridge.readChat(0)
    LLMAgent.lastSeq = max or 0
    print("[LLM] enabled, chat seq " .. tostring(LLMAgent.lastSeq) .. ", store " .. tostring(LLMStore.dir))
end

function LLMAgent.disable()
    if type(LLMTalk) == "table" and type(LLMTalk.cancel) == "function" then pcall(LLMTalk.cancel, "disabled") end
    LLMAgent.on = false
    LLMAgent.pending = nil
    LLMAgent.pendingText = nil
    LLMAgent.pendingKind = nil
    LLMAgent.pendingAt = nil
    LLMAgent.pendingTalk = nil
    LLMAgent.quietApplied = nil
    gateAllows, gateSkips, gateLast = 0, 0, nil
    if type(LLMVoice) == "table" and type(LLMVoice.stopAll) == "function" then pcall(LLMVoice.stopAll) end
    LLMBridge.quiet(false)
    if Bridge ~= nil then
        Bridge.talkNoise = "off"
        Bridge.talkWhisper = false
    end
    print("[LLM] disabled")
end

function LLMAgent.onResult(id, ok, text)
    if id ~= LLMAgent.pending then return end
    if LLMStore ~= nil and type(LLMStore.writeLLMResponse) == "function" then
        pcall(LLMStore.writeLLMResponse, text)
    end
    if not LLMAgent.canRespond() then
        local failed = ok ~= "1"
        if type(LLMTalk) == "table" and type(LLMTalk.cancel) == "function" then pcall(LLMTalk.cancel, "norespond") end
        LLMAgent.pending = nil
        LLMAgent.pendingText = nil
        LLMAgent.pendingKind = nil
        LLMAgent.pendingAt = nil
        LLMAgent.pendingTalk = nil
        if failed then LLMAgent.speakError("request failed: " .. tostring(text)) end
        return
    end
    if LLMAgent.pendingKind == "talk" and type(LLMTalk) == "table" and type(LLMTalk.onResult) == "function" then
        LLMTalk.onResult(id, ok, text)
        return
    end
    local asked = LLMAgent.pendingText
    LLMAgent.pending = nil
    LLMAgent.pendingText = nil
    LLMAgent.pendingKind = nil
    LLMAgent.pendingAt = nil
    LLMAgent.pendingTalk = nil
    if ok == "1" and type(text) == "string" and text ~= "" then
        text = string.gsub(text, "[\r\n]+", " ")
        text = string.gsub(text, "^%s+", "")
        text = string.gsub(text, "%s+$", "")
        local tone = nil
        if type(LLMConfig) == "table" and type(LLMConfig.stripTone) == "function" then
            text, tone = LLMConfig.stripTone(text)
        end
        text = string.gsub(text, "^%s*You%s*%[D%d+%s+%d+:%d+%]%s*:?%s*", "")
        text = string.gsub(text, "^%s*You%s*:%s*", "")
        text = string.gsub(text, "^%s*user%s*%[D%d+%s+%d+:%d+%]%s*:?%s*", "")
        text = string.gsub(text, "^%s*user%s*:%s*", "")
        if type(LLMConfig) == "table" and type(LLMConfig.stripTone) == "function" then
            local tone2 = nil
            text, tone2 = LLMConfig.stripTone(text)
            if tone == nil then tone = tone2 end
        end
        local df, dr = nil, nil
        if type(LLMConfig) == "table" and type(LLMConfig.stripBond) == "function" then
            text, df, dr = LLMConfig.stripBond(text)
        end
        if type(LLMConfig) == "table" and type(LLMConfig.stripQuotes) == "function" then
            text = LLMConfig.stripQuotes(text)
        end
        if #text > 300 then text = string.sub(text, 1, 300) end
        if text ~= "" then
            if df ~= nil or dr ~= nil then
                df, dr = tonumber(df), tonumber(dr)
                if df ~= nil then
                    if df > 2 then df = 2 elseif df < -2 then df = -2 end
                end
                if dr ~= nil then
                    if dr > 2 then dr = 2 elseif dr < -2 then dr = -2 end
                end
                if LLMConfig.get("llmBondEnabled") ~= false
                    and BridgeSocial ~= nil and type(BridgeSocial.llmAward) == "function" then
                    pcall(BridgeSocial.llmAward, df or 0, dr or 0)
                end
            end
            local released = false
            local function release()
                if released then return end
                released = true
                if Bridge ~= nil and type(Bridge.markSpeech) == "function" then pcall(Bridge.markSpeech) end
                LLMBridge.say(text)
            end
            if type(LLMVoice) == "table" and type(LLMVoice.say) == "function" then
                LLMVoice.say("chat", text, release, tone)
            else
                release()
            end
            if asked ~= nil and LLMStore.dir ~= nil then
                pcall(LLMStore.addTurn, asked, text)
            end
        end
    else
        LLMAgent.speakError("request failed: " .. tostring(text))
    end
end

function LLMAgent.requestTalk(id, pool, text)
    if type(LLMTalk) == "table" and type(LLMTalk.request) == "function" then
        return LLMTalk.request(id, pool, text)
    end
end

function LLMAgent.tick()
    if type(LLMVoice) == "table" and type(LLMVoice.tick) == "function" then pcall(LLMVoice.tick) end
    LLMAgent.frame = LLMAgent.frame + 1
    if LLMAgent.frame % TICK_EVERY ~= 0 then return end

    if LLMAgent.frame % CONFIG_EVERY == 0 then
        local want = LLMConfig.get("enabled") == true
        if want and not LLMAgent.on then LLMAgent.enable() end
        if not want and LLMAgent.on then LLMAgent.disable() end
        if want and LLMAgent.on then
            local mode = LLMConfig.quietMode()
            if LLMAgent.quietApplied ~= mode then
                LLMBridge.quiet(mode == "quiet")
                LLMAgent.quietApplied = mode
            end
            if Bridge ~= nil then
                Bridge.talkNoise = LLMConfig.talkNoise()
                Bridge.talkWhisper = LLMConfig.get("talkWhisper") == true
            end
        end
    end

    local api = LLMConfig.class()
    if api == nil or type(api.poll) ~= "function" then
        if LLMAgent.on then LLMAgent.speakError("LLM API unavailable") end
        return
    end
    local r = api.poll()
    if r ~= nil then
        local id, ok, text = string.match(r, "^([^|]*)|([^|]*)|(.*)$")
        if id ~= nil then
            if string.sub(id, 1, 5) == "test-" then
                if type(LLMTest) == "table" and type(LLMTest.onResult) == "function" then
                    LLMTest.onResult(id, ok, text)
                end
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
        return
    end

    if not LLMAgent.on then return end
    if LLMAgent.pending ~= nil and LLMAgent.pendingKind == "talk"
        and getTimestampMs() - (LLMAgent.pendingAt or 0) > 5000 then
        LLMTalk.timeout()
    end
    if LLMAgent.pending ~= nil and LLMAgent.pendingKind == "chat" then
        local timeout = (tonumber(LLMConfig.get("timeout")) or 30) * 1000 + 5000
        if getTimestampMs() - (LLMAgent.pendingAt or 0) > timeout then
            LLMAgent.pending = nil
            LLMAgent.pendingText = nil
            LLMAgent.pendingKind = nil
            LLMAgent.pendingAt = nil
            LLMAgent.speakError("chat request timed out")
        end
    end
    if LLMAgent.pending ~= nil then return end
    if LLMAgent.count >= (tonumber(LLMConfig.get("sessionLimit")) or 100) then return end

    local now = getTimestampMs()
    if now - LLMAgent.lastAt < 1500 then return end

    local lines, max = LLMBridge.readChat(LLMAgent.lastSeq)
    LLMAgent.lastSeq = max or LLMAgent.lastSeq
    if #lines == 0 then return end
    if not LLMAgent.canRespond() then return end
    local name = LLMAgent.name()
    for _, m in ipairs(lines) do
        if m.author ~= name and type(m.text) == "string" and m.text ~= "" then
            local awareness = nil
            if type(LLMAwareness) == "table" and type(LLMAwareness.build) == "function" then
                pcall(function() awareness = LLMAwareness.build() end)
            end
            local packed = nil
            if LLMStore.dir ~= nil then
                local lines = 50
                if LLMConfig ~= nil and type(LLMConfig.recentLines) == "function" then
                    lines = LLMConfig.recentLines()
                end
                local turns = LLMStore.recentTurns(math.max(1, math.floor(lines / 2)))
                packed = LLMStore.packMessages(systemPrompt(name), turns, m.text, awareness)
            end
            local tokens = tonumber(LLMConfig.get("maxTokens")) or 120
            local temp = tonumber(LLMConfig.get("temperature")) or 0.8
            local level = LLMConfig.reasoning()
            local dialect = LLMConfig.reasoningDialect(LLMConfig.get("provider"))
            local meta = {
                model = LLMConfig.get("model"),
                tokens = tokens,
                temp = temp,
                reasoning = level,
                reasoningDialect = dialect,
            }
            if packed ~= nil and type(api.requestMessages) == "function" then
                meta.transport = "requestMessages"
                pcall(LLMStore.writeLastPromptPacked, packed, meta)
                LLMAgent.pending = api.requestMessages(packed, tokens, temp, level, dialect)
                if LLMAgent.pending == nil then
                    LLMAgent.speakError("requestMessages returned nil")
                    return
                end
            elseif type(api.request) == "function" then
                local user = m.text
                if awareness ~= nil then user = user .. "\n" .. awareness end
                meta.transport = "request"
                pcall(LLMStore.writeLastPrompt, {
                    { role = "system", text = systemPrompt(name) },
                    { role = "user", text = user },
                }, meta)
                LLMAgent.pending = api.request(systemPrompt(name), user, tokens, temp, level, dialect)
                if LLMAgent.pending == nil then
                    LLMAgent.speakError("request returned nil")
                    return
                end
            else
                LLMAgent.speakError("LLM request API missing")
                return
            end
            LLMAgent.pendingKind = "chat"
            LLMAgent.pendingAt = now
            LLMAgent.pendingText = m.text
            LLMAgent.lastAt = now
            LLMAgent.count = LLMAgent.count + 1
            break
        end
    end
end

Events.OnTick.Add(LLMAgent.tick)
Events.OnGameStart.Add(function()
    if type(LLMTalk) == "table" and type(LLMTalk.cancel) == "function" then pcall(LLMTalk.cancel, "reset") end
    LLMAgent.on = false
    LLMAgent.pending = nil
    LLMAgent.pendingText = nil
    LLMAgent.pendingKind = nil
    LLMAgent.pendingAt = nil
    LLMAgent.pendingTalk = nil
    LLMAgent.quietApplied = nil
    LLMAgent.errorAt = 0
    LLMAgent.lastSeq = 0
    LLMAgent.count = 0
    LLMAgent.frame = 0
    LLMStore.dir = nil
    LLMStore.init()
    if type(LLMVoice) == "table" and type(LLMVoice.stopAll) == "function" then pcall(LLMVoice.stopAll) end
    if Bridge ~= nil then
        Bridge.talkNoise = "off"
        Bridge.talkWhisper = false
    end
end)
