LLMMemory = LLMMemory or {}

local function fmt(m)
    if LLMRecent ~= nil and type(LLMRecent.formatMemory) == "function" then
        return LLMRecent.formatMemory(m)
    end
    return tostring(m.stamp or "") .. " " .. tostring(m.tag or "") .. ": " .. tostring(m.text or "")
end

function LLMMemory.command(parts, line)
    if LLMStore == nil or type(LLMStore.readMemories) ~= "function" then
        return "memory: LLM store not loaded"
    end
    pcall(LLMStore.init)
    local sub = parts[3]
    if sub == nil or sub == "list" or sub == "show" then
        local list = LLMStore.readMemories()
        if #list == 0 then return "memory: none stored" end
        local out = {}
        for i = 1, #list do
            local m = list[i]
            out[#out + 1] = string.format("%d %s w%d %s", m.id, tostring(m.tag), tonumber(m.weight) or 1, fmt(m))
        end
        return "memory " .. tostring(#list) .. ": " .. table.concat(out, " | ")
    end
    if sub == "inject" then
        local list = LLMStore.topMemoryRecords()
        if #list == 0 then return "memory inject: none" end
        local out = {}
        for i = 1, #list do out[#out + 1] = fmt(list[i]) end
        return "memory inject " .. tostring(#list) .. ": " .. table.concat(out, " | ")
    end
    if sub == "add" then
        local text = Bridge.decode(Bridge.tail(line, 3))
        if text == nil or text == "" then return "memory add <text>" end
        local id = LLMStore.addMemory("test", 1, text)
        if id == nil then return "memory add: refused (memoryMax 0 or empty)" end
        return "memory added id " .. tostring(id)
    end
    if sub == "clear" or sub == "wipe" then
        LLMStore.writeMemories({})
        return "memory cleared"
    end
    if sub == "prune" then
        LLMStore.pruneMemories()
        return "memory pruned, " .. tostring(#LLMStore.readMemories()) .. " left"
    end
    if sub == "count" then
        return "memory count " .. tostring(#LLMStore.readMemories())
    end
    if sub == "status" or sub == "config" then
        return string.format("memory max=%d inject=%d keepDays=%d stored=%d",
            LLMStore.memoryMax(), LLMStore.memoryInject(), LLMStore.memoryKeepDays(), #LLMStore.readMemories())
    end
    return "memory [list|inject|add <text>|clear|prune|count|status]"
end

Bridge = Bridge or {}
Bridge.extraCommands = Bridge.extraCommands or {}
Bridge.extraCommands.memory = LLMMemory.command
