require "ProjectALife/ModLoot/ALifeModLoot"

ProjectALife = ProjectALife or {}

local Admin = { adapters = {} }
ProjectALife.ModLootAdmin = Admin

function Admin.writeFile(name, lines, append)
    if type(Admin.adapters.write) == "function" then return Admin.adapters.write(name, lines) end
    if type(getFileWriter) ~= "function" then return false end
    local ok, writer = pcall(getFileWriter, name, true, append == true)
    if not ok or writer == nil then return false end
    writer:write(table.concat(lines, "\n") .. "\n")
    writer:close()
    return true
end

function Admin.exists(name)
    if type(Admin.adapters.exists) == "function" then return Admin.adapters.exists(name) end
    if type(getFileReader) ~= "function" then return false end
    local ok, reader = pcall(getFileReader, name, false)
    if not ok or reader == nil then return false end
    reader:close()
    return true
end

function Admin.toggleTemplate()
    local ModLoot = ProjectALife.ModLoot
    local Data = ProjectALife.ModLootData
    if Admin.exists(Data.modsFile) then return false end
    local lines = { "# one line per mod id: modid=on or modid=off (default on)" }
    local ids = {}
    for _, id in ipairs(ModLoot.modOrder) do
        if not ModLoot.isVanilla(id) then ids[#ids + 1] = id end
    end
    table.sort(ids)
    for _, id in ipairs(ids) do lines[#lines + 1] = id .. "=on" end
    return Admin.writeFile(Data.modsFile, lines)
end

function Admin.run(player, args)
    local ModLoot = ProjectALife.ModLoot
    local Data = ProjectALife.ModLootData
    args = type(args) == "table" and args or {}
    if ModLoot == nil or not ModLoot.anyOn() then return { ok = false, reason = "feature_off", text = "Modded gear rows are off" } end
    local action = tostring(args.action or "dump")
    local lines
    if action == "rescan" then
        local started = ModLoot.begin()
        lines = { started and "classifier restarted" or "classifier could not start: " .. tostring(ModLoot.state) }
    elseif action == "status" then
        lines = { ModLoot.qaLine() }
    else
        if ModLoot.state ~= "done" then
            return { ok = false, reason = "not_ready", text = "Classifier is " .. tostring(ModLoot.state) .. ", try again in a moment" }
        end
        lines = ModLoot.dumpLines()
        lines[#lines + 1] = ModLoot.qaLine()
        Admin.writeFile(Data.reportFile, lines)
        Admin.toggleTemplate()
    end
    for index = 1, #lines do print("[ALIFE-MODLOOT] " .. lines[index]) end
    return { ok = true, lines = lines, text = lines[1] }
end

function Admin.handle(Service, player, args)
    local answer = Admin.run(player, args)
    Service.sendReply(player, "adminModLootResult", answer)
    return answer.ok == true
end

return Admin
