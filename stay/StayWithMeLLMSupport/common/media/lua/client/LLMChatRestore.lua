LLMChatRestore = LLMChatRestore or {}
LLMChatRestore.done = false
LLMChatRestore.frames = 0

function LLMChatRestore.reset()
    LLMChatRestore.done = false
    LLMChatRestore.frames = 0
end

local function replay(max)
    if LLMStore == nil or type(LLMStore.readHistory) ~= "function" then return end
    if BridgeChat == nil or type(BridgeChat.addLine) ~= "function" then return end
    max = math.floor(tonumber(max) or 20)
    if max < 1 then max = 1 end
    local turns = LLMStore.readHistory()
    local lines = {}
    for i = 1, #turns do
        local turn = turns[i]
        lines[#lines + 1] = { text = turn.player, companion = false }
        lines[#lines + 1] = { text = turn.reply, companion = true }
    end
    local start = #lines - max + 1
    if start < 1 then start = 1 end
    local name = "Player"
    pcall(function()
        local p = getPlayer()
        if p ~= nil then
            local n = p:getDisplayName()
            if type(n) == "string" and n ~= "" then name = n end
        end
    end)
    local companion = "Companion"
    pcall(function()
        local n = BridgeChat.companionName()
        if type(n) == "string" and n ~= "" then companion = n end
    end)
    local cr, cg, cb = 0.95, 0.55, 0.75
    pcall(function()
        local r, g, b = Bridge.speechColor()
        if type(r) == "number" and type(g) == "number" and type(b) == "number" then
            cr, cg, cb = r, g, b
        end
    end)
    for i = start, #lines do
        local line = lines[i]
        if line.companion then
            BridgeChat.addLine(companion, line.text, cr, cg, cb)
        else
            BridgeChat.addLine(name, line.text, 0.75, 0.85, 1.0)
        end
    end
end

local function run()
    if LLMConfig == nil or type(LLMConfig.get) ~= "function" then return end
    if LLMConfig.get("chatRestore") ~= false then
        replay(tonumber(LLMConfig.get("chatRestoreMessages")) or 20)
    end
    if LLMConfig.get("enabled") == true then
        pcall(BridgeChat.show)
    end
end

function LLMChatRestore.tick()
    if LLMChatRestore.done then return end
    LLMChatRestore.frames = LLMChatRestore.frames + 1
    if LLMChatRestore.frames > 600 then
        LLMChatRestore.done = true
        return
    end
    if BridgeChat == nil or BridgeChat.ready ~= true or BridgeChat.own ~= true then return end
    if ISChat == nil or ISChat.instance == nil then return end
    if LLMStore == nil then
        LLMChatRestore.done = true
        return
    end
    if LLMStore.dir == nil then
        pcall(LLMStore.init)
    end
    if LLMStore.dir == nil then
        LLMChatRestore.done = true
        return
    end
    LLMChatRestore.done = true
    run()
end

Events.OnGameStart.Add(LLMChatRestore.reset)
Events.OnTick.Add(LLMChatRestore.tick)
