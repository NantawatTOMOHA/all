LLMTalk = LLMTalk or {}

LLMTalk.ACTION_PHRASE = {
    Chat = "You chat with her.",
    Joke = "You tell her a joke.",
    Compliment = "You compliment her.",
    Thanks = "You thank her.",
    Comfort = "You comfort her.",
    Flirt = "You flirt with her.",
    Handshake = "You shake her hand.",
    FistBump = "You bump fists with her.",
    ShoulderMassage = "You massage her shoulders.",
    Hug = "You hug her.",
    SlowDance = "You slow dance with her.",
    Kiss = "You kiss her.",
    Ask = "You ask her for something.",
}

local function cleanReply(text)
    if type(text) ~= "string" then return "", nil end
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
    if type(LLMConfig) == "table" and type(LLMConfig.stripBond) == "function" then
        text = LLMConfig.stripBond(text)
    end
    if type(LLMConfig) == "table" and type(LLMConfig.stripQuotes) == "function" then
        text = LLMConfig.stripQuotes(text)
    end
    if #text > 300 then text = string.sub(text, 1, 300) end
    return text, tone
end

local function speak(text, tone)
    if Bridge == nil then return end
    local released = false
    local function release()
        if released then return end
        released = true
        if type(Bridge.markSpeech) == "function" then pcall(Bridge.markSpeech) end
        if type(Bridge.say) == "function" then pcall(Bridge.say, text, { talk = true }) end
    end
    if type(LLMVoice) == "table" and type(LLMVoice.say) == "function" then
        LLMVoice.say("talk", text, release, tone)
    else
        release()
    end
end

local function storeTurn(phrase, reply)
    if LLMStore ~= nil and LLMStore.dir ~= nil and type(LLMStore.addTurn) == "function" then
        pcall(LLMStore.addTurn, phrase, reply)
    end
end

local function submit(source, user, record)
    local api = LLMConfig.class()
    if api == nil then return false end
    local name = "the companion"
    if LLMAgent ~= nil and type(LLMAgent.name) == "function" then
        local ok, n = pcall(LLMAgent.name)
        if ok and type(n) == "string" and n ~= "" then name = n end
    end
    local system = nil
    if LLMAgent ~= nil and type(LLMAgent.systemPrompt) == "function" then
        system = LLMAgent.systemPrompt(name)
    end
    if type(system) ~= "string" or system == "" then system = "You are the companion." end
    local tokens = tonumber(LLMConfig.get("maxTokens")) or 120
    local temp = tonumber(LLMConfig.get("temperature")) or 0.8
    local level = LLMConfig.reasoning()
    local dialect = LLMConfig.reasoningDialect(LLMConfig.get("provider"))
    local packed = nil
    if LLMStore ~= nil and type(LLMStore.packMessages) == "function" and LLMStore.dir ~= nil then
        local turns = {}
        local awareness = nil
        if source ~= "auto" then
            local lines = 50
            if LLMConfig ~= nil and type(LLMConfig.recentLines) == "function" then
                lines = LLMConfig.recentLines()
            end
            turns = LLMStore.recentTurns(math.max(1, math.floor(lines / 2)))
            if type(LLMAwareness) == "table" and type(LLMAwareness.build) == "function" then
                pcall(function() awareness = LLMAwareness.build() end)
            end
        end
        packed = LLMStore.packMessages(system, turns, user, awareness)
    end
    local meta = {
        model = LLMConfig.get("model"),
        tokens = tokens,
        temp = temp,
        reasoning = level,
        reasoningDialect = dialect,
    }
    local pending = nil
    if packed ~= nil and type(api.requestMessages) == "function" then
        meta.transport = "requestMessages"
        pcall(LLMStore.writeLastPromptPacked, packed, meta)
        pending = api.requestMessages(packed, tokens, temp, level, dialect)
    elseif type(api.request) == "function" then
        meta.transport = "request"
        pcall(LLMStore.writeLastPrompt, {
            { role = "system", text = system },
            { role = "user", text = user },
        }, meta)
        pending = api.request(system, user, tokens, temp, level, dialect)
    end
    if pending == nil then return false end
    LLMAgent.pending = pending
    LLMAgent.pendingKind = "talk"
    LLMAgent.pendingAt = getTimestampMs()
    record.source = source
    LLMAgent.pendingTalk = record
    return true
end

function LLMTalk.request(id, pool, text)
    if type(text) ~= "string" or text == "" then return end
    if type(LLMAgent) ~= "table" or type(LLMAgent.canRespond) ~= "function" or not LLMAgent.canRespond() then return end
    if LLMConfig == nil or type(LLMConfig.get) ~= "function" or LLMConfig.get("enabled") ~= true then
        if Bridge ~= nil and type(Bridge.speakText) == "function" then pcall(Bridge.speakText, text) end
        return
    end
    if LLMAgent == nil or LLMAgent.pending ~= nil then
        speak(text)
        return
    end
    local phrase = LLMTalk.ACTION_PHRASE[id] or ("You " .. tostring(id) .. ".")
    local user = "Player action: " .. phrase .. " She would normally say: \"" .. text
        .. "\". Reword it in her voice with the same meaning and tone. Reply with only the line, without quotation marks."
    local record = { id = id, pool = pool, text = text, phrase = phrase }
    if not submit("talk", user, record) then
        speak(text)
    end
end

function LLMTalk.requestAuto(kind, text, deliver)
    if type(text) ~= "string" or text == "" then return false end
    if type(deliver) ~= "function" then return false end
    if type(LLMAgent) ~= "table" or type(LLMAgent.canRespond) ~= "function" or not LLMAgent.canRespond() then return false end
    if LLMConfig == nil or type(LLMConfig.get) ~= "function" or LLMConfig.get("enabled") ~= true then return false end
    if LLMAgent.pending ~= nil then return false end
    local user = "She would normally say: \"" .. text
        .. "\". Reword it in her voice with the same meaning and tone. Reply with only the line, without quotation marks."
    return submit("auto", user, { id = "auto", text = text, kind = kind, deliver = deliver })
end

function LLMTalk.deliver(talk, line, tone)
    if type(talk) ~= "table" then return end
    local deliver = talk.deliver
    talk.deliver = nil
    if type(deliver) == "function" then pcall(deliver, line, tone) end
end

function LLMTalk.cancel(reason)
    local talk = nil
    if LLMAgent ~= nil then
        talk = LLMAgent.pendingTalk
        LLMAgent.pending = nil
        LLMAgent.pendingKind = nil
        LLMAgent.pendingAt = nil
        LLMAgent.pendingTalk = nil
    end
    if talk == nil or talk.source ~= "auto" then return end
    if reason == "norespond" or reason == "mode" then
        LLMTalk.deliver(talk, talk.text, nil)
    else
        talk.deliver = nil
    end
end

function LLMTalk.onResult(id, ok, text)
    if LLMAgent == nil or id ~= LLMAgent.pending then return end
    local talk = LLMAgent.pendingTalk
    LLMAgent.pending = nil
    LLMAgent.pendingKind = nil
    LLMAgent.pendingAt = nil
    LLMAgent.pendingTalk = nil
    if talk == nil then return end
    if type(LLMAgent.canRespond) ~= "function" or not LLMAgent.canRespond() then
        if talk.source == "auto" then LLMTalk.deliver(talk, talk.text, nil) end
        return
    end
    local reply = nil
    local tone = nil
    if ok == "1" then reply, tone = cleanReply(text) end
    if talk.source == "auto" then
        if reply == nil or reply == "" then
            LLMTalk.deliver(talk, talk.text, nil)
        else
            LLMTalk.deliver(talk, reply, tone)
        end
        return
    end
    if reply == nil or reply == "" then
        reply = talk.text
        tone = nil
    end
    speak(reply, tone)
    storeTurn(talk.phrase, reply)
end

function LLMTalk.timeout()
    if LLMAgent == nil or LLMAgent.pendingKind ~= "talk" then return end
    local talk = LLMAgent.pendingTalk
    LLMAgent.pending = nil
    LLMAgent.pendingKind = nil
    LLMAgent.pendingAt = nil
    LLMAgent.pendingTalk = nil
    if talk == nil then return end
    if talk.source == "auto" then
        LLMTalk.deliver(talk, talk.text, nil)
        return
    end
    if type(LLMAgent.canRespond) ~= "function" or not LLMAgent.canRespond() then return end
    speak(talk.text)
    storeTurn(talk.phrase, talk.text)
end

function LLMTalk.install()
    if Bridge ~= nil then
        Bridge.talkVoice = LLMTalk.request
    end
end

LLMTalk.install()

if Events ~= nil and Events.OnGameStart ~= nil then
    Events.OnGameStart.Add(function() pcall(LLMTalk.install) end)
end
