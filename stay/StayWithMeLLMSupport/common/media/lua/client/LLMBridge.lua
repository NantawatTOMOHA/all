LLMBridge = LLMBridge or {}
LLMBridge.nextNum = nil
LLMBridge.warned = false

local IN_FILE = "bridge/in.txt"
local OUT_FILE = "bridge/out.txt"
local CHAT_FILE = "bridge/chat.txt"
local RESULTS_FILE = "bridge/results.txt"

local function sharedReader(name)
    if type(Bridge) == "table" and type(Bridge.sharedReader) == "function" then
        return Bridge.sharedReader(name)
    end
    return nil
end

local function sharedAppender(name)
    if type(Bridge) == "table" and type(Bridge.sharedAppender) == "function" then
        return Bridge.sharedAppender(name)
    end
    return nil
end

function LLMBridge.maxInNumber()
    local max = 0
    local r = sharedReader(IN_FILE)
    if r == nil then return 0 end
    while true do
        local line = r:readLine()
        if line == nil then break end
        local n = tonumber(string.match(line, "^(%d+)"))
        if n ~= nil and n > max then max = n end
    end
    r:close()
    return max
end

local function ackFromOut()
    local ack = 0
    local r = sharedReader(OUT_FILE)
    if r == nil then return 0 end
    while true do
        local line = r:readLine()
        if line == nil then break end
        local k, v = string.match(line, "^([^=]+)=(.*)$")
        if k == "ack" then ack = tonumber(v) or 0 end
    end
    r:close()
    return ack
end

function LLMBridge.append(cmd)
    if LLMBridge.nextNum == nil then
        LLMBridge.nextNum = math.max(LLMBridge.maxInNumber(), ackFromOut())
        if LLMBridge.nextNum > 0 and not LLMBridge.warned then
            LLMBridge.warned = true
            print("[LLM] in.txt already holds commands up to " .. tostring(LLMBridge.nextNum)
                .. "; appending above that number")
        end
    end
    LLMBridge.nextNum = LLMBridge.nextNum + 1
    local w = sharedAppender(IN_FILE)
    if w == nil then return nil end
    w:write(tostring(LLMBridge.nextNum) .. " " .. cmd .. "\r\n")
    w:close()
    return LLMBridge.nextNum
end

local function isPlainAscii(text)
    for i = 1, #text do
        if string.byte(text, i) > 127 then return false end
    end
    return true
end

function LLMBridge.say(text)
    if text == nil or text == "" then return nil end
    local cmd
    if isPlainAscii(text) then
        cmd = "say " .. text
    else
        cmd = "say hex:" .. BridgeChat.toHex(text)
    end
    return LLMBridge.append(cmd)
end

function LLMBridge.readChat(lastSeq)
    local out = {}
    local max = lastSeq or 0
    local r = sharedReader(CHAT_FILE)
    if r == nil then return out, max end
    while true do
        local line = r:readLine()
        if line == nil then break end
        local seq, author, text = string.match(line, "^(%d+)%s+(%S+)%s+(.*)$")
        if seq ~= nil then
            seq = tonumber(seq)
            if seq ~= nil then
                if seq > max then max = seq end
                if seq > (lastSeq or 0) then
                    local a, t = author, text
                    pcall(function()
                        a = BridgeChat.fromHex(author)
                        t = BridgeChat.fromHex(text)
                    end)
                    out[#out + 1] = { seq = seq, author = a, text = t }
                end
            end
        end
    end
    r:close()
    return out, max
end

function LLMBridge.readOut()
    local t = {}
    local r = sharedReader(OUT_FILE)
    if r == nil then return t end
    while true do
        local line = r:readLine()
        if line == nil then break end
        local k, v = string.match(line, "^([^=]+)=(.*)$")
        if k ~= nil then t[k] = v end
    end
    r:close()
    return t
end

function LLMBridge.readResult(num)
    if num == nil then return nil end
    local r = sharedReader(RESULTS_FILE)
    if r == nil then return nil end
    local found = nil
    while true do
        local line = r:readLine()
        if line == nil then break end
        local n, reply = string.match(line, "^(%d+)%s+(.*)$")
        if tonumber(n) == num then found = reply end
    end
    r:close()
    return found
end

function LLMBridge.quiet(on)
    return LLMBridge.append("quiet " .. (on and "on" or "off"))
end

function LLMBridge.diagOn()
    return LLMBridge.append("diag on")
end
