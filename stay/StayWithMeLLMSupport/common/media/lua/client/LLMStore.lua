LLMStore = LLMStore or {}

LLMStore.ROOT = "bridge/llm"
LLMStore.MAX_MEMORIES = 60
LLMStore.MAX_TURNS = 200
LLMStore.KEEP_TURNS = 100
LLMStore.INJECT_MEMORIES = 12
LLMStore.INJECT_TURNS = 10

LLMStore.dir = nil
LLMStore.nextMem = 1
LLMStore.nextTurn = 1

local function cfgNumber(id, fallback)
    if LLMConfig == nil or type(LLMConfig.get) ~= "function" then return fallback end
    local v = tonumber(LLMConfig.get(id))
    if v == nil or v ~= v then return fallback end
    return v
end

function LLMStore.memoryMax()
    return math.floor(cfgNumber("memoryMax", LLMStore.MAX_MEMORIES))
end

function LLMStore.memoryInject()
    return math.floor(cfgNumber("memoryInject", LLMStore.INJECT_MEMORIES))
end

function LLMStore.memoryKeepDays()
    return math.floor(cfgNumber("memoryKeepDays", 30))
end

function LLMStore.day()
    local d = 0
    pcall(function() d = getGameTime():getDay() end)
    d = tonumber(d)
    if d == nil or d ~= d then d = 0 end
    return math.floor(d)
end

LLMStore.SAVE_KEY = "SWMLLM"
LLMStore.saveId = nil
LLMStore.modDataReady = false

local function sanitize(text)
    local s = tostring(text or "")
    s = string.gsub(s, "[^%w%-_]", "_")
    if s == "" then s = "unknown" end
    return s
end

local function legacyWorldKey()
    local key = nil
    pcall(function()
        local w = getWorld()
        key = tostring(w:getGameMode()) .. "_" .. tostring(w:getWorld())
    end)
    if key == nil or key == "" then key = "save" end
    return sanitize(key)
end

local function isMpClient()
    local mp = false
    pcall(function() mp = isClient() == true end)
    return mp
end

local function readStoredId()
    local id = nil
    pcall(function()
        if ModData == nil or type(ModData.get) ~= "function" then return end
        local t = ModData.get(LLMStore.SAVE_KEY)
        if type(t) == "table" then
            local v = t.saveId
            if type(v) == "string" and v ~= "" then id = v end
        end
    end)
    return id
end

local function storeId(id)
    local ok = false
    pcall(function()
        if ModData == nil or type(ModData.getOrCreate) ~= "function" then return end
        local t = ModData.getOrCreate(LLMStore.SAVE_KEY)
        if type(t) == "table" then
            t.saveId = id
            ok = true
        end
    end)
    return ok
end

function LLMStore.resetSaveId()
    LLMStore.saveId = nil
end

function LLMStore.saveKey()
    if LLMStore.saveId ~= nil then return LLMStore.saveId end

    if isMpClient() then
        LLMStore.saveId = legacyWorldKey()
        return LLMStore.saveId
    end

    local stored = readStoredId()
    if stored ~= nil then
        LLMStore.saveId = sanitize(stored)
        return LLMStore.saveId
    end

    if not LLMStore.modDataReady then return legacyWorldKey() end

    local id = legacyWorldKey()
    if storeId(id) then
        LLMStore.saveId = id
        return id
    end
    return id
end

function LLMStore.onGlobalModData(key, data)
    if key ~= LLMStore.SAVE_KEY then return end
    LLMStore.modDataReady = true
    local id = nil
    if type(data) == "table" and type(data.saveId) == "string" and data.saveId ~= "" then
        id = data.saveId
    end
    if id == nil then id = readStoredId() end
    if id == nil then return end
    local nextId = sanitize(id)
    if LLMStore.saveId == nextId then return end
    LLMStore.saveId = nextId
    LLMStore.dir = nil
    pcall(LLMStore.init)
end

local function worldKey()
    return LLMStore.saveKey()
end

local function playerKey()
    local name = nil
    pcall(function()
        local p = getPlayer()
        if p ~= nil then name = p:getUsername() end
    end)
    if name == nil or name == "" then
        pcall(function()
            local p = getPlayer()
            if p ~= nil then name = p:getDisplayName() end
        end)
    end
    if name == nil or name == "" then name = "player" end
    return sanitize(name)
end

function LLMStore.path(file)
    if LLMStore.dir == nil then return nil end
    return LLMStore.dir .. "/" .. file
end

local function hasWorld()
    local ok = false
    pcall(function()
        local w = getWorld()
        local p = getPlayer()
        ok = w ~= nil and p ~= nil
    end)
    return ok
end

function LLMStore.init()
    if not hasWorld() then
        LLMStore.dir = nil
        return nil
    end
    local dir = LLMStore.ROOT .. "/" .. worldKey() .. "/" .. playerKey()
    if LLMStore.dir == dir then return dir end
    LLMStore.dir = dir
    LLMStore.nextMem = 1
    LLMStore.nextTurn = 1
    pcall(LLMStore.seedSettings)
    return dir
end

function LLMStore.seedSettings()
    if LLMStore.dir == nil then return false end
    local path = LLMStore.path("settings.txt")
    if path == nil then return false end
    if getModStorage():exists(path) then
        return false
    end
    if LLMConfig == nil or type(LLMConfig.get) ~= "function" then return false end
    return LLMStore.writeSettings({
        model = LLMConfig.get("model"),
        temperature = LLMConfig.get("temperature"),
        maxTokens = LLMConfig.get("maxTokens"),
        systemPrompt = LLMConfig.get("systemPrompt"),
    })
end

function LLMStore.readLines(file)
    local out = {}
    local path = LLMStore.path(file)
    if path == nil then return out end
    local r = getModStorage():reader(path)
    if r == nil then return out end
    while true do
        local line = r:readLine()
        if line == nil then break end
        if line ~= "" then out[#out + 1] = line end
    end
    r:close()
    return out
end

function LLMStore.writeLines(file, lines)
    local path = LLMStore.path(file)
    if path == nil then return false end
    local w = getModStorage():writer(path)
    if w == nil then return false end
    for i = 1, #lines do
        w:write(lines[i] .. "\r\n")
    end
    w:close()
    return true
end

function LLMStore.appendLine(file, line)
    local path = LLMStore.path(file)
    if path == nil then return false end
    local w = getModStorage():appender(path)
    if w == nil then return false end
    w:write(line .. "\r\n")
    w:close()
    return true
end

local function hex(text)
    local ok, out = pcall(BridgeChat.toHex, tostring(text))
    if ok and type(out) == "string" then return out end
    return ""
end

local function unhex(text)
    local ok, out = pcall(BridgeChat.fromHex, tostring(text))
    if ok and type(out) == "string" then return out end
    return ""
end

function LLMStore.readSettings()
    local t = {}
    local lines = LLMStore.readLines("settings.txt")
    for i = 1, #lines do
        local k, v = string.match(lines[i], "^([^=]+)=(.*)$")
        if k ~= nil then
            if k == "systemPrompt" then
                t[k] = unhex(v)
            else
                t[k] = v
            end
        end
    end
    return t
end

function LLMStore.writeSettings(t)
    local lines = {}
    if t.model ~= nil then lines[#lines + 1] = "model=" .. tostring(t.model) end
    if t.temperature ~= nil then lines[#lines + 1] = "temperature=" .. tostring(t.temperature) end
    if t.maxTokens ~= nil then lines[#lines + 1] = "maxTokens=" .. tostring(t.maxTokens) end
    if t.systemPrompt ~= nil then lines[#lines + 1] = "systemPrompt=" .. hex(t.systemPrompt) end
    return LLMStore.writeLines("settings.txt", lines)
end

function LLMStore.readMemories()
    local out = {}
    local lines = LLMStore.readLines("memories.txt")
    for i = 1, #lines do
        local id, tag, weight, day, stamp, text = string.match(lines[i], "^mem|(%d+)|([^|]*)|(%d+)|(%d+)|([^|]*)|(.*)$")
        if id == nil then
            id, tag, weight, day, text = string.match(lines[i], "^mem|(%d+)|([^|]*)|(%d+)|(%d+)|(.*)$")
            stamp = nil
        end
        if id == nil then
            id, tag, weight, text = string.match(lines[i], "^mem|(%d+)|([^|]*)|(%d+)|(.*)$")
            day = 0
            stamp = nil
        end
        if id ~= nil then
            local n = tonumber(id)
            if n ~= nil then
                if n >= LLMStore.nextMem then LLMStore.nextMem = n + 1 end
                local d = tonumber(day) or 0
                local s = stamp
                if s == nil or s == "" then
                    if d <= 0 then s = "D?" else s = "D" .. tostring(d) end
                end
                out[#out + 1] = { id = n, tag = tag, weight = tonumber(weight) or 1, day = d, stamp = s, text = unhex(text) }
            end
        end
    end
    return out
end

function LLMStore.writeMemories(list)
    local lines = {}
    for i = 1, #list do
        local m = list[i]
        local stamp = m.stamp
        if stamp == nil or stamp == "" then
            local d = tonumber(m.day) or 0
            if d <= 0 then stamp = "D?" else stamp = "D" .. tostring(d) end
        end
        lines[#lines + 1] = "mem|" .. tostring(m.id) .. "|" .. tostring(m.tag) .. "|"
            .. tostring(m.weight) .. "|" .. tostring(m.day or 0) .. "|" .. tostring(stamp) .. "|" .. hex(m.text)
    end
    return LLMStore.writeLines("memories.txt", lines)
end

function LLMStore.addMemory(tag, weight, text, day, stamp)
    if type(text) ~= "string" or text == "" then return nil end
    local max = LLMStore.memoryMax()
    if max <= 0 then return nil end
    day = math.floor(tonumber(day) or LLMStore.day())
    stamp = tostring(stamp or LLMStore.stamp())
    LLMStore.pruneMemories()
    local list = LLMStore.readMemories()
    for i = 1, #list do
        if list[i].text == text then return list[i].id end
    end
    local m = { id = LLMStore.nextMem, tag = tag or "event", weight = tonumber(weight) or 1, day = day, stamp = stamp, text = text }
    LLMStore.nextMem = LLMStore.nextMem + 1
    list[#list + 1] = m
    if #list > max then
        table.sort(list, function(a, b)
            if a.weight ~= b.weight then return a.weight > b.weight end
            return a.id > b.id
        end)
        local kept = {}
        for i = 1, max do kept[i] = list[i] end
        list = kept
    end
    LLMStore.writeMemories(list)
    return m.id
end

function LLMStore.addMemoryOnce(key, weight, text, day)
    if type(key) ~= "string" or key == "" then return nil end
    local list = LLMStore.readMemories()
    for i = 1, #list do
        if list[i].tag == key then return list[i].id end
    end
    return LLMStore.addMemory(key, weight, text, day)
end

function LLMStore.pruneMemories()
    local keep = LLMStore.memoryKeepDays()
    if keep <= 0 then return end
    local now = LLMStore.day()
    local list = LLMStore.readMemories()
    local out = {}
    local dropped = false
    for i = 1, #list do
        local m = list[i]
        local day = tonumber(m.day) or 0
        if day > 0 and (now - day) > keep then
            dropped = true
        else
            out[#out + 1] = m
        end
    end
    if dropped then LLMStore.writeMemories(out) end
end

function LLMStore.topMemoryRecords(count)
    local max = LLMStore.memoryMax()
    if max <= 0 then return {} end
    local limit = tonumber(count) or LLMStore.memoryInject()
    if limit <= 0 then return {} end
    local list = LLMStore.readMemories()
    table.sort(list, function(a, b)
        if a.weight ~= b.weight then return a.weight > b.weight end
        return a.id > b.id
    end)
    local out = {}
    for i = 1, math.min(limit, #list) do
        out[#out + 1] = list[i]
    end
    return out
end

function LLMStore.topMemories(count)
    local list = LLMStore.topMemoryRecords(count)
    local out = {}
    for i = 1, #list do
        out[#out + 1] = list[i].text
    end
    return out
end

function LLMStore.readHistory()
    local out = {}
    local lines = LLMStore.readLines("history.txt")
    for i = 1, #lines do
        local seq, stamp, player, reply = string.match(lines[i], "^turn|(%d+)|([^|]*)|([^|]*)|(.*)$")
        if seq == nil then
            seq, player, reply = string.match(lines[i], "^turn|(%d+)|([^|]*)|(.*)$")
            stamp = nil
        end
        if seq ~= nil then
            local n = tonumber(seq)
            if n ~= nil then
                if n >= LLMStore.nextTurn then LLMStore.nextTurn = n + 1 end
                out[#out + 1] = { seq = n, stamp = stamp or "?", player = unhex(player), reply = unhex(reply) }
            end
        end
    end
    return out
end

function LLMStore.stamp()
    local gt = nil
    pcall(function() gt = getGameTime() end)
    if gt == nil then
        local t = nil
        pcall(function() t = os.date("%H:%M") end)
        if type(t) ~= "string" then t = "?" end
        return "D? " .. t
    end
    local d, h, m = 0, 0, 0
    pcall(function()
        d = gt:getDay()
        h = gt:getHour()
        m = gt:getMinutes()
    end)
    return string.format("D%d %02d:%02d", d, h, m)
end

function LLMStore.addTurn(playerText, replyText)
    local seq = LLMStore.nextTurn
    LLMStore.nextTurn = seq + 1
    local stamp = LLMStore.stamp()
    LLMStore.appendLine("history.txt", "turn|" .. tostring(seq) .. "|" .. stamp .. "|" .. hex(playerText) .. "|" .. hex(replyText))
    local count = 0
    local lines = LLMStore.readLines("history.txt")
    count = #lines
    if count > LLMStore.MAX_TURNS then
        local keep = {}
        local start = count - LLMStore.KEEP_TURNS + 1
        for i = start, count do keep[#keep + 1] = lines[i] end
        LLMStore.writeLines("history.txt", keep)
    end
    return seq
end

function LLMStore.recentTurns(count)
    local list = LLMStore.readHistory()
    local out = {}
    local start = #list - (count or LLMStore.INJECT_TURNS) + 1
    if start < 1 then start = 1 end
    for i = start, #list do out[#out + 1] = list[i] end
    return out
end

function LLMStore.packMessages(systemText, turns, playerText, awarenessText)
    local lines = {}
    local sysParts = {}
    local sys = systemText or ""
    sysParts[#sysParts + 1] = "---\n\n[WHO YOU ARE]\n" .. sys .. "\n"
    local inject = LLMStore.injectBlock()
    if inject ~= nil and inject ~= "" then
        sysParts[#sysParts + 1] = "---\n\n" .. inject .. "\n"
    end
    local recent = nil
    if type(LLMRecent) == "table" and type(LLMRecent.buildBlock) == "function" then
        pcall(function() recent = LLMRecent.buildBlock() end)
    end
    if recent ~= nil and recent ~= "" then
        sysParts[#sysParts + 1] = "---\n\n" .. recent .. "\n"
    end
    local events = nil
    if type(LLMRecent) == "table" and type(LLMRecent.buildEventBlock) == "function" then
        pcall(function() events = LLMRecent.buildEventBlock() end)
    end
    if events ~= nil and events ~= "" then
        sysParts[#sysParts + 1] = "---\n\n" .. events .. "\n"
    end
    if #turns > 0 then
        sysParts[#sysParts + 1] = "---\n\n[CONVERSATIONS]\nRecent conversation. \"You\" is the NPC; \"User\" is the player.\n"
    end
    lines[#lines + 1] = "system|" .. hex(table.concat(sysParts, "\n"))
    for i = 1, #turns do
        local stamp = turns[i].stamp
        local prefix = (type(stamp) == "string" and stamp ~= "") and ("[" .. stamp .. "]: ") or ""
        lines[#lines + 1] = "user|" .. hex("user " .. prefix .. tostring(turns[i].player or ""))
        lines[#lines + 1] = "assistant|" .. hex("You " .. prefix .. tostring(turns[i].reply or ""))
    end
    local now = LLMStore.stamp()
    local nowPrefix = (type(now) == "string" and now ~= "") and ("[" .. now .. "]: ") or ""
    local userText = "---\n\n[PLAYER SAID]\nThis is the last thing the player said. Respond to it.\n\nuser " .. nowPrefix .. tostring(playerText or "")
    if type(awarenessText) == "string" and awarenessText ~= "" then
        userText = userText .. "\n\n---\n\n" .. awarenessText
    end
    lines[#lines + 1] = "user|" .. hex(userText)
    return table.concat(lines, "\n")
end

function LLMStore.bondLine()
    local rel = nil
    pcall(function()
        if BridgeData ~= nil and type(BridgeData.relOf) == "function" then
            rel = BridgeData.relOf(Bridge.store)
        end
    end)
    if rel == nil then return nil end

    local days = tonumber(rel.days) or 0
    local f = tonumber(rel.f) or 0
    local r = tonumber(rel.r) or 0

    local tier = "Known"
    pcall(function()
        if BridgeData ~= nil and type(BridgeData.relTier) == "function" then
            tier = BridgeData.relTier(rel)
        end
    end)

    local phrase = "You barely know them. Do not volunteer anything."
    if tier == "Cold" then
        phrase = "You do not trust them. Say as little as you can."
    elseif tier == "Pal" then
        phrase = "You are getting along. You can tease them."
    elseif tier == "Friend" then
        phrase = "You are friends. You can admit you are glad they are here."
    elseif tier == "Close" then
        phrase = "You are close. You can say the true thing instead of the safe one."
    end

    local line = "[BOND]\nHow close you are to the player. It changes what you are willing to admit, never how you speak.\nDay " .. tostring(days) .. " together. " .. phrase

    local romance = false
    pcall(function()
        if BridgeSocial ~= nil and type(BridgeSocial.romanceOpen) == "function" then
            romance = BridgeSocial.romanceOpen(rel) == true
        end
    end)
    if romance then
        if r >= 50 then
            line = line .. " You love them. You have not said it plainly."
        elseif r >= 25 then
            line = line .. " Something is there. Neither of you has said it."
        end
    end
    return line
end

function LLMStore.injectBlock()
    local parts = {}
    parts[#parts + 1] = "[OUTPUT FORMAT]\nWrite only the words she says. Never wrap the reply in quotation marks and never put quotation marks around the whole line."
    local bond = LLMStore.bondLine()
    if bond ~= nil then parts[#parts + 1] = bond end
    if LLMConfig == nil or type(LLMConfig.get) ~= "function" or LLMConfig.get("llmBondEnabled") ~= false then
        parts[#parts + 1] = "[BOND RULES]\nEnd every reply with one hidden tag in this exact form: <<BOND X Y>>\nX is a plain integer from -2 to 2 for friendship; Y is a plain integer from -2 to 2 for romance.\nX comes first, Y comes second. Write only the two numbers between <<BOND and >>.\nPositive when the player is kind, 0 when neutral, negative when cruel.\nGood example: <<BOND 1 0>>\nBad examples: <<BOND df 1 dr 0>>, <<BOND friendship=1 romance=0>>, <<BOND 1>>\nThe tag is removed before speaking. Never mention it and never put it anywhere except the very end of the reply."
    end
    local ttsOn = false
    if LLMConfig ~= nil and type(LLMConfig.ttsLines) == "function" then
        pcall(function() ttsOn = LLMConfig.ttsLines() ~= "off" end)
    end
    if ttsOn then
        parts[#parts + 1] = "[VOICE TONE]\nStart every reply with one bracketed tone tag from this list: [sassy], [angry], [calm], [tired], [worried], [happy], [sad], [urgent], [whisper], [flirty], [cold], [scared], [relieved], [playful].\nUse only one tag, put it before the words you say, and never use any other brackets. The tag is removed before display and sets how the line is voiced."
    end
    local mems = LLMStore.topMemoryRecords(LLMStore.memoryInject())
    if #mems > 0 then
        local lines = {}
        for i = 1, #mems do
            local line = nil
            if LLMRecent ~= nil and type(LLMRecent.formatMemory) == "function" then
                line = LLMRecent.formatMemory(mems[i])
            end
            if type(line) ~= "string" or line == "" then
                line = tostring(mems[i].stamp or "") .. " " .. tostring(mems[i].text or "")
            end
            lines[#lines + 1] = line
        end
        parts[#parts + 1] = "[REMEMBER]\nDurable milestones from earlier days, most important first.\n" .. table.concat(lines, "\n")
    end
    if #parts == 0 then return nil end
    return table.concat(parts, "\n\n")
end

LLMStore.LAST_PROMPT = "bridge/llm/lastprompt.txt"

local function stampNow()
    local t = nil
    pcall(function() t = os.date("%Y-%m-%d %H:%M:%S") end)
    if type(t) ~= "string" or t == "" then t = "unknown" end
    return t
end

function LLMStore.writeLastPrompt(messages, meta)
    local path = LLMStore.LAST_PROMPT
    if type(path) ~= "string" or path == "" then return false end

    local out = {}
    out[#out + 1] = "sent " .. stampNow()
    if LLMStore.dir ~= nil then out[#out + 1] = "store " .. tostring(LLMStore.dir) end
    if type(meta) == "table" then
        if meta.model ~= nil and tostring(meta.model) ~= "" then
            out[#out + 1] = "model " .. tostring(meta.model)
        end
        if meta.tokens ~= nil then out[#out + 1] = "maxTokens " .. tostring(meta.tokens) end
        if meta.temp ~= nil then out[#out + 1] = "temperature " .. tostring(meta.temp) end
        if meta.reasoning ~= nil then out[#out + 1] = "reasoning " .. tostring(meta.reasoning) end
        if meta.reasoningDialect ~= nil then out[#out + 1] = "reasoningDialect " .. tostring(meta.reasoningDialect) end
        if meta.transport ~= nil then out[#out + 1] = "transport " .. tostring(meta.transport) end
    end
    out[#out + 1] = ""

    for i = 1, #messages do
        local m = messages[i]
        out[#out + 1] = tostring(m.text or "")
    end

    local w = getModStorage():writer(path)
    if w == nil then return false end
    for i = 1, #out do w:write(out[i] .. "\r\n") end
    w:close()
    return true
end

function LLMStore.decodePacked(packed)
    local messages = {}
    if type(packed) ~= "string" then return messages end
    for line in string.gmatch(packed .. "\n", "([^\n]*)\n") do
        local role, body = string.match(line, "^([^|]*)|(.*)$")
        if role ~= nil and role ~= "" then
            messages[#messages + 1] = { role = role, text = unhex(body) }
        end
    end
    return messages
end

function LLMStore.writeLastPromptPacked(packed, meta)
    return LLMStore.writeLastPrompt(LLMStore.decodePacked(packed), meta)
end

LLMStore.RESPONSE_FILE = "bridge/llm/llmresponse.txt"

function LLMStore.writeLLMResponse(text)
    if type(text) ~= "string" then text = tostring(text or "") end
    local w = getModStorage():writer(LLMStore.RESPONSE_FILE)
    if w == nil then return false end
    w:write(text)
    w:close()
    return true
end

if Events ~= nil and Events.OnReceiveGlobalModData ~= nil then
    Events.OnReceiveGlobalModData.Add(function(key, data)
        pcall(LLMStore.onGlobalModData, key, data)
    end)
end

if Events ~= nil and Events.OnInitGlobalModData ~= nil then
    Events.OnInitGlobalModData.Add(function()
        LLMStore.modDataReady = true
        LLMStore.saveId = nil
        LLMStore.dir = nil
        pcall(LLMStore.init)
    end)
end

if Events ~= nil and Events.OnGameStart ~= nil then
    Events.OnGameStart.Add(function()
        LLMStore.saveId = nil
        LLMStore.dir = nil
        pcall(LLMStore.init)
    end)
end